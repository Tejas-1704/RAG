import oci
import os
import json
import sys

compartment_id = "ocid1.compartment.oc1..aaaaaaaacqxr3j2qbhntidg2s32gb67lv7ydpbfkvcazqvnjfsaxj3vdxr7a"

config = oci.config.from_file(file_location="config/config", profile_name="DEFAULT")
endpoint = "https://inference.generativeai.uk-london-1.oci.oraclecloud.com"

client = oci.generative_ai_inference.GenerativeAiInferenceClient(
    config=config,
    service_endpoint=endpoint,
    retry_strategy=oci.retry.NoneRetryStrategy(),
    timeout=(10, 240)
)

prompt = "Who are you?"
content = oci.generative_ai_inference.models.TextContent(text=prompt)
message = oci.generative_ai_inference.models.Message(role="USER", content=[content])

chat_request = oci.generative_ai_inference.models.GenericChatRequest(
    api_format=oci.generative_ai_inference.models.BaseChatRequest.API_FORMAT_GENERIC,
    messages=[message],
    max_tokens=4096,
    temperature=0.5,
    frequency_penalty=0,
    presence_penalty=0,
    top_p=0.75,
    top_k=-1
)

chat_detail = oci.generative_ai_inference.models.ChatDetails(
    serving_mode=oci.generative_ai_inference.models.OnDemandServingMode(
        model_id="ocid1.generativeaimodel.oc1.uk-london-1.amaaaaaask7dceyach2dyu6g5w5ocnvbkto2g76wxitj3rpddplsqoxqh2lq"
    ),
    chat_request=chat_request,
    compartment_id=compartment_id
)

response = client.chat(chat_detail)
# print("response1::::", response)
# print("response2::::", response.data)
# print("response3::::", response.data.chat_response)
print("response3::::", response.data.chat_response.choices[0].message.content[0].text)

