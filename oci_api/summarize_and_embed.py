import os
import sys
import oci
import glob
import math

"""
Script purpose:
Build a search engine for .prc files in oci_api/PRC/ using OCI Generative AI.
1) Index all .prc files: summarize each code with LLM, embed the summary.
2) Search: Take natural language query, embed it, compare with stored embeddings using cosine similarity, return top 3 results with file path, summary, and code.

Prerequisites:
- OCI Python SDK installed (pip install oci)
- OCI config present at oci_api/config/config with a valid DEFAULT profile
- PRC folder in oci_api/ containing .prc files

Run:
  python -m oci_api.summarize_and_embed
or
  python oci_api.summarize_and_embed.py
"""

COMPARTMENT_ID = "ocid1.compartment.oc1..aaaaaaaacqxr3j2qbhntidg2s32gb67lv7ydpbfkvcazqvnjfsaxj3vdxr7a"
OCI_GAI_ENDPOINT = "https://inference.generativeai.uk-london-1.oci.oraclecloud.com"
# Reuse model id from existing api.py
OCI_GAI_MODEL_ID = "ocid1.generativeaimodel.oc1.uk-london-1.amaaaaaask7dceyach2dyu6g5w5ocnvbkto2g76wxitj3rpddplsqoxqh2lq"




def _config_dir() -> str:
    return os.path.dirname(os.path.abspath(__file__))


def _root_dir() -> str:
    return os.path.abspath(os.path.join(_config_dir(), ".."))


def read_prc_source() -> str:
    prc_path = os.path.join(_root_dir(), "pr_backup_table_custom.prc")
    try:
        with open(prc_path, "r", encoding="utf-8") as f:
            return f.read()
    except UnicodeDecodeError:
        with open(prc_path, "r", encoding="latin-1") as f:
            return f.read()


def build_oci_gai_client():
    # Load config adjacent to this script: ./config/config
    cfg_path = os.path.join(_config_dir(), "config", "config")
    config = oci.config.from_file(file_location=cfg_path, profile_name="DEFAULT")
    client = oci.generative_ai_inference.GenerativeAiInferenceClient(
        config=config,
        service_endpoint=OCI_GAI_ENDPOINT,
        retry_strategy=oci.retry.NoneRetryStrategy(),
        timeout=(10, 240),
    )
    return client


def summarize_code_with_oci(client, code: str) -> str:
    prompt = (
        "You are a senior PL/SQL engineer. Summarize what this code does so that I can search the code using natural language later using the given sumary by you. Explain all key logic "
        # "Respond as a single concise sentence without extra commentary.\n\n"
        "Code:\n```sql\n" + code + "\n```"
    )

    content = oci.generative_ai_inference.models.TextContent(text=prompt)
    message = oci.generative_ai_inference.models.Message(role="USER", content=[content])

    chat_request = oci.generative_ai_inference.models.GenericChatRequest(
        api_format=oci.generative_ai_inference.models.BaseChatRequest.API_FORMAT_GENERIC,
        messages=[message],
        max_tokens=4000,
        temperature=0.2,
        frequency_penalty=0,
        presence_penalty=0,
        top_p=0.9,
        top_k=-1,
    )

    chat_detail = oci.generative_ai_inference.models.ChatDetails(
        serving_mode=oci.generative_ai_inference.models.OnDemandServingMode(
            model_id=OCI_GAI_MODEL_ID
        ),
        chat_request=chat_request,
        compartment_id=COMPARTMENT_ID,
    )

    resp = client.chat(chat_detail)
    # Extract text safely
    try:
        text = resp.data.chat_response.choices[0].message.content[0].text
    except Exception:
        # Fallback to stringifying whole response if structure differs
        text = str(resp.data)
    return text.strip()


def embed_with_oci(client, text: str):
    embed_details = oci.generative_ai_inference.models.EmbedTextDetails(
        inputs=[text],
        serving_mode=oci.generative_ai_inference.models.OnDemandServingMode(
            model_id="cohere.embed-english-v3.0"
        ),
        compartment_id=COMPARTMENT_ID,
    )

    resp = client.embed_text(embed_details)
    embedding = resp.data.embeddings[0]
    return embedding


def cosine_similarity(a, b):
    dot = sum(x * y for x, y in zip(a, b))
    norm_a = math.sqrt(sum(x ** 2 for x in a))
    norm_b = math.sqrt(sum(x ** 2 for x in b))
    if norm_a == 0 or norm_b == 0:
        return 0
    return dot / (norm_a * norm_b)


def build_index(client):
    prc_dir = os.path.join(_config_dir(), "PRC")
    index = {}
    prc_files = glob.glob(os.path.join(prc_dir, "*.prc"))
    if not prc_files:
        print(f"No .prc files found in {prc_dir}. Please ensure the PRC folder exists with .prc files.")
        sys.exit(1)
    for prc_file in prc_files:
        try:
            # Try UTF-8 first, fallback to latin-1 for files with special characters
            try:
                with open(prc_file, "r", encoding="utf-8") as f:
                    code = f.read()
            except UnicodeDecodeError:
                with open(prc_file, "r", encoding="latin-1") as f:
                    code = f.read()

            try:
                summary = summarize_code_with_oci(client, code)
            except Exception as e:
                summary = f"Failed to summarize: {e}"
                print(f"Failed to summarize {prc_file}: {e}")

            try:
                embedding = embed_with_oci(client, summary)
            except Exception as e:
                embedding = []
                print(f"Failed to embed {prc_file}: {e}")

            index[prc_file] = {'embedding': embedding, 'summary': summary, 'code': code}
            print(f"Indexed: {prc_file}")
        except Exception as e:
            print(f"Failed to read {prc_file}: {e}")
    return index


def search(query, index, client):
    try:
        query_emb = embed_with_oci(client, query)
    except Exception as e:
        print(f"Failed to embed query: {e}")
        return
    similarities = []
    for path, data in index.items():
        if data['embedding']:
            sim = cosine_similarity(query_emb, data['embedding'])
            similarities.append((sim, path))
    if not similarities:
        print("No searchable files with embeddings.")
        return
    similarities.sort(reverse=True)
    top3 = similarities[:3]  # Changed to top 3 as per comment
    for sim, path in top3:
        data = index[path]
        print(f"Similarity: {sim:.4f}")
        print(f"File: {path}")
        print(f"Summary: {data['summary']}")
        print("---")


def main():
    try:
        client = build_oci_gai_client()
    except Exception as e:
        print(f"Failed to initialize OCI Generative AI client: {e}", file=sys.stderr)
        sys.exit(1)

    print("Building index from PRC files...")
    index = build_index(client)
    print(f"Index built with {len(index)} files.")

    target_file = "spGetCutoffTime_custom.prc"
    matching_keys = [k for k in index.keys() if k.endswith(target_file)]
    if matching_keys:
        print(f"{target_file}:: ", index[matching_keys[0]]['summary'])
    else:
        print(f"{target_file} not found in index.")

    print("\nIndexed files and summaries:")
    for path, data in index.items():
        print(f"File: {path}")
        print(f"Summary: {data['summary']}")
        print("---")

    print("\nEnter search queries in natural language. Type 'quit' to exit.")
    while True:
        query = input("Search query: ").strip()
        if query.lower() == 'quit':
            break
        if not query:
            continue
        print("\nTop 3 results:")
        search(query, index, client)
        print()


if __name__ == "__main__":
    main()
