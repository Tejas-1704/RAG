CREATE OR REPLACE PROCEDURE spTDCCUpdForTxn_h_custom(ipKeyString IN SPResultTbl.KeyString%TYPE,
													ipAppDate IN Sysparamtbl.DateToday%TYPE,
													ipModuleID IN ConsolidatedTxnTbl.ModuleID%TYPE) 
IS
/***************************************************************************************************************************
**  This source is part of the Oracle FLEXCUBE Investor Services Software System
**  and is copyrighted by Oracle Financial Services Software Limited.
**  All rights reserved.  No part of this work may be reproduced,
**  stored in a retrieval system, adopted or transmitted in any form or
**  by any means, electronic, mechanical, photographic, graphic,
**  optic recording or otherwise, translated in any language or
**  computer language, without the prior written permission of
**  Oracle Financial Services Software Limited.
**
**  Oracle Financial Services Software Limited.
**  10-11, SDF I, SEEPZ, Andheri (East),
**  MUMBAI - 400 096.
**  INDIA
**
**  Copyright © 1995 - 2024 by
**  Oracle Financial Services Software Limited.
**
**  Procedure Name      :   spTDCCUpdForTxn_h_custom
**  File Name           :   spTDCCUpdForTxn_h_custom.prc
**  Date of creation    :   09-May-2024
**  Written by          :   Joseph R K
**  Release             :   FCIS-14.7 - HSBC TAO - TDCC
**  Purpose             :   This procedure is writen for BOD activity = 1111.5 to auto update the Payment mode for future dated transactions that falls after TDCC effectivedate (as per fund and UH TDCC configuration).
**
***************************************************************************************************************************
**  CHANGE LOG
**  ---------------------
**  Last Modified By      : 
**  Last modified on      : 
**  Reason                : 

**********************************************************************************************/

tPrevAppDate Sysparamtbl.DateYesterday%TYPE;
tCurrAppDate Sysparamtbl.DateToday%TYPE;

--master cursor that picks from temp table
CURSOR c_Txns
IS 
SELECT DISTINCT FUNDID, UNITHOLDERID FROM TDCCUPDATETEMPTBL_CUSTOM
WHERE KEYSTRING = ipKeyString
ORDER BY FUNDID, UNITHOLDERID;

--child cursor to get Fund and UH TDCC details
CURSOR c_Tdcc_Fund_UH (in_FundID CONSOLIDATEDTXNTBL.FUNDID%TYPE,
					   in_UH CONSOLIDATEDTXNTBL.UNITHOLDERID%TYPE)
IS
SELECT c.fundid, a.transactiontype, a.reftype, b.TDCCeffectivedate, uh.UnitholderID, uhc.SettlementMethod, uhc.TDCCeffectiveDate as UHTDCCeffectiveDate, uhi.UHACCOUNTTYPE, uh.CIFNUMBER
FROM Tdcccstbl_custom a, FundCustomInfoTbl_Custom b, FunddemographicsTbl c, Unitholdertbl_custom uhc, Unitholdertbl uh, UnitholderInfotbl uhi
WHERE a.FundId(+) = c.FundId
AND b.FundId = c.FundId
AND a.RuleEffectiveDate(+) = c.RuleEffectiveDate
AND b.RuleEffectiveDate = c.RuleEffectiveDate
AND c.LatestRule <> 0
AND c.AUTH_STAT = 'A'
AND c.FundID = in_FundID
AND uhc.UnitholderID(+) = uh.UnitholderID
AND uhi.UnitholderID = uh.UnitholderID
AND uh.UnitholderID = in_UH
AND uh.AUTH_STAT = 'A';

PROCEDURE Dbg (p_Msg VARCHAR2)  
IS
	l_Msg     VARCHAR2 (32767);
BEGIN
	l_Msg := 'spTDCCUpdForTxn_h_custom ==> ' || p_Msg;
	Debug.PR_Debug ('UT' ,l_Msg);
END Dbg;

BEGIN

	Dbg('Inside spTDCCUpdForTxn_h_custom');	
	
	Dbg('ipKeyString=>'||ipKeyString);
	Dbg('ipAppDate=>'||ipAppDate);
	
	tCurrAppDate := pkgGlobal.AppDate;
	tPrevAppDate := pkgGlobal.DateYesterday;	
	Dbg('tCurrAppDate=>'||tCurrAppDate);
	Dbg('tPrevAppDate=>'||tPrevAppDate);
	
	BEGIN
	
		DELETE FROM TDCCUPDATETEMPTBL_CUSTOM;
		
		--Inserting all valid future dated 02/03/04 transactions that belonged to UH and Fund that were modified yesterday or became LatestRule today
		--Only Subscriptions/Redemptions/Liquidations to be considered here
		INSERT INTO TDCCUPDATETEMPTBL_CUSTOM
		(
		SELECT ipKeyString AS KEYSTRING, ipAppDate AS APPDATE, 
		TRANSACTIONNUMBER, FUNDID, UNITHOLDERID, ORDERRECEIVEDDATE, TRANSACTIONDATE, TRANSACTIONTYPE, REFTYPE,
		PAYMENTMODE, SUBPAYMENTMODE AS OLDSUBPAYMENTMODE, SUBPAYMENTMODE AS NEWSUBPAYMENTMODE, NULL AS PROCESSED
		FROM CONSOLIDATEDTXNTBL
		WHERE UNITHOLDERID IN
							(SELECT b.UnitholderID
							 FROM Unitholdertbl b
							 WHERE TRUNC(b.Checker_Dt_Stamp) = tPrevAppDate --UH that were modified yesterday
							 AND b.Checker_Dt_Stamp IS NOT NULL
							 AND b.AUTH_STAT = 'A')
		AND ORDERRECEIVEDDATE >= tCurrAppDate
		AND TRANSACTIONTYPE IN ('02','03')
		AND REFTYPE IN ('02','03','LD')		
		AND OLDTRANSACTIONNUMBER IS NULL
		AND RECORD_STAT = 'O' AND ONCE_AUTH = 'Y'
		UNION
		SELECT ipKeyString AS KEYSTRING, ipAppDate AS APPDATE, 
		TRANSACTIONNUMBER, FUNDID, UNITHOLDERID, ORDERRECEIVEDDATE, TRANSACTIONDATE, TRANSACTIONTYPE, REFTYPE,
		PAYMENTMODE, SUBPAYMENTMODE AS OLDSUBPAYMENTMODE, SUBPAYMENTMODE AS NEWSUBPAYMENTMODE, NULL AS PROCESSED
		FROM CONSOLIDATEDTXNTBL
		WHERE FUNDID IN
					(
					SELECT c.fundid 
					FROM FunddemographicsTbl c
					WHERE c.RuleEffectiveDate = tCurrAppDate --Fund that became LatestRule today
					AND c.LatestRule <> 0
					AND c.AUTH_STAT = 'A'
					UNION
					SELECT c.fundid 
					FROM FunddemographicsTbl c
					WHERE c.LatestRule <> 0
					AND TRUNC(c.Checker_Dt_Stamp) = tPrevAppDate --LatestRule Fund that were modified yesterday 
					AND c.Checker_Dt_Stamp IS NOT NULL
					AND c.AUTH_STAT = 'A'
					)
		AND ORDERRECEIVEDDATE >= tCurrAppDate
		AND TRANSACTIONTYPE IN ('02','03')
		AND REFTYPE IN ('02','03','LD')
		AND OLDTRANSACTIONNUMBER IS NULL
		AND RECORD_STAT = 'O' AND ONCE_AUTH = 'Y'
		);
		Dbg('Number of Rows Inserted into TDCCUPDATETEMPTBL_CUSTOM=>'||SQL%ROWCOUNT);
	
	EXCEPTION
		WHEN OTHERS THEN
			Dbg('Failed when Inserting into TDCCUPDATETEMPTBL_CUSTOM=>'||SQLERRM);
			ROLLBACK;
	END;
	
	----------------------------------------------------------------------

	FOR EachTxn IN c_Txns --master cursor
	LOOP	
		Dbg('inside c_Txns cursor');
		Dbg('EachTxn.FundID=>'||EachTxn.FundID);
		Dbg('EachTxn.UnitholderID=>'||EachTxn.UnitholderID);
		
		--Lets get Fund and UH details for each distinct FundID-UnitholderID combination
		FOR EachFundUH IN c_Tdcc_Fund_UH (EachTxn.FundID, EachTxn.UnitholderID) LOOP
			
			SAVEPOINT TDCCTxn_Custom1;
			
			--Fund details
			Dbg('EachFundUH.transactiontype=>'||EachFundUH.transactiontype);
			Dbg('EachFundUH.reftype=>'||EachFundUH.reftype);
			Dbg('EachFundUH.TDCCeffectivedate=>'||EachFundUH.TDCCeffectivedate);
			
			--UH details
			Dbg('EachFundUH.SettlementMethod=>'||EachFundUH.SettlementMethod);
			Dbg('EachFundUH.UHTDCCeffectiveDate=>'||EachFundUH.UHTDCCeffectiveDate);

			--For cases where Fund and Uh TDCC maintenances exist
			IF EachFundUH.FundID IS NOT NULL
			AND EachFundUH.UnitholderID IS NOT NULL 
			AND EachFundUH.TransactionType IS NOT NULL 
			AND EachFundUH.RefType IS NOT NULL 
			AND EachFundUH.TDCCeffectivedate IS NOT NULL 
			AND EachFundUH.UHTDCCeffectiveDate IS NOT NULL 
			AND EachFundUH.SettlementMethod IS NOT NULL			
			THEN	
			
				Dbg('EachFundUH.UHACCOUNTTYPE=>'||EachFundUH.UHACCOUNTTYPE);
				Dbg('EachFundUH.CIFNUMBER=>'||EachFundUH.CIFNUMBER);
				
				--If UH is Sub Account, then get TDCC maintenance from its Master Nominee account
				IF NVL(EachFundUH.UHACCOUNTTYPE,'#') = 'SA' AND EachFundUH.CIFNUMBER IS NOT NULL THEN
					Dbg('This UH is Sub account UH, getting details from master nominee account');
					SELECT UHC.SETTLEMENTMETHOD, UHC.TDCCEFFECTIVEDATE
					INTO EachFundUH.SettlementMethod , EachFundUH.UHTDCCeffectiveDate
					FROM UNITHOLDERTBL_CUSTOM UHC, UNITHOLDERINFOTBL UHI, UNITHOLDERTBL UH
					WHERE UHC.Unitholderid = UHI.Unitholderid
					AND UHC.Unitholderid = UH.Unitholderid
					AND UH.CIFNUMBER = EachFundUH.CIFNUMBER
					AND UHI.UHACCOUNTTYPE = '9';
				END IF;
				Dbg('EachFundUH.SettlementMethod@end=>'||EachFundUH.SettlementMethod);
				Dbg('EachFundUH.UHTDCCeffectiveDate@end=>'||EachFundUH.UHTDCCeffectiveDate);			
			
				--case when UH and Fund TDCC Effective dates are met
				BEGIN				
					UPDATE TDCCUPDATETEMPTBL_CUSTOM
					SET NEWSUBPAYMENTMODE = 'TS'
					,PROCESSED = 'Y'
					WHERE FundID = EachFundUH.FundID
					AND UnitholderID = EachFundUH.UnitholderID
					AND Transactiontype = EachFundUH.Transactiontype
					AND RefType = EachFundUH.RefType
					AND OrderReceivedDate >= EachFundUH.TDCCeffectiveDate 					
					AND OrderReceivedDate >= EachFundUH.UHTDCCeffectiveDate
					AND EachFundUH.SettlementMethod = 'TD' 
					AND EachFundUH.TDCCeffectiveDate IS NOT NULL
					AND EachFundUH.UHTDCCeffectiveDate IS NOT NULL
					AND Processed IS NULL;				
					Dbg('Number of Rows updated in TDCCUPDATETEMPTBL_CUSTOM@1=>'||SQL%ROWCOUNT);
				EXCEPTION
					WHEN OTHERS THEN
						Dbg('Failed when updating TDCCUPDATETEMPTBL_CUSTOM@AAA=>'||SQLERRM);
						ROLLBACK TO TDCCTxn_Custom1;
						CONTINUE;
				END;

				--case when UH or Fund TDCC Effective dates are not met now but Fund and UH TDCC maintenances exist
				BEGIN					
					--when OldSubPaymentMode was 'TS'
					UPDATE TDCCUPDATETEMPTBL_CUSTOM
					SET NEWSUBPAYMENTMODE = PAYMENTMODE
					,PROCESSED = 'Y'
					WHERE FundID = EachFundUH.FundID
					AND UnitholderID = EachFundUH.UnitholderID
					AND Transactiontype = EachFundUH.Transactiontype
					AND RefType = EachFundUH.RefType								
					AND OldSubPaymentMode = 'TS'
					AND (OrderReceivedDate < EachFundUH.TDCCeffectiveDate OR OrderReceivedDate < EachFundUH.UHTDCCeffectiveDate OR EachFundUH.SettlementMethod <> 'TD')
					AND EachFundUH.TDCCeffectiveDate IS NOT NULL 
					AND EachFundUH.UHTDCCeffectiveDate IS NOT NULL
					AND Processed IS NULL;
					Dbg('Number of Rows updated in TDCCUPDATETEMPTBL_CUSTOM@2=>'||SQL%ROWCOUNT);					

					--when OldSubPaymentMode was not 'TS'. To ensure all txns of TDCCUPDATETEMPTBL_CUSTOM are covered.				
					UPDATE TDCCUPDATETEMPTBL_CUSTOM
					SET NEWSUBPAYMENTMODE = OLDSUBPAYMENTMODE
					,PROCESSED = 'Y'
					WHERE FundID = EachFundUH.FundID
					AND UnitholderID = EachFundUH.UnitholderID
					AND Transactiontype = EachFundUH.Transactiontype
					AND RefType = EachFundUH.RefType
					AND OldSubPaymentMode <> 'TS'
					AND (OrderReceivedDate < EachFundUH.TDCCeffectiveDate OR OrderReceivedDate < EachFundUH.UHTDCCeffectiveDate OR EachFundUH.SettlementMethod <> 'TD')
					AND EachFundUH.TDCCeffectiveDate IS NOT NULL 
					AND EachFundUH.UHTDCCeffectiveDate IS NOT NULL
					AND Processed IS NULL;
					Dbg('Number of Rows updated in TDCCUPDATETEMPTBL_CUSTOM@3=>'||SQL%ROWCOUNT);
					
				EXCEPTION
					WHEN OTHERS THEN
						Dbg('Failed when updating TDCCUPDATETEMPTBL_CUSTOM@BBB=>'||SQLERRM);		
						ROLLBACK TO TDCCTxn_Custom1;
						CONTINUE;
				END;
			
			ELSE
				--case when UH or Fund TDCC Effective dates are not available now.
				--this can happen if user rolls-back/deletes the UH and Fund TDCC maintenances.
				BEGIN		
					--when OldSubPaymentMode was 'TS'
					UPDATE TDCCUPDATETEMPTBL_CUSTOM
					SET NEWSUBPAYMENTMODE = PAYMENTMODE
					,PROCESSED = 'Y'
					WHERE FundID = EachFundUH.FundID
					AND UnitholderID = EachFundUH.UnitholderID
					AND OldSubPaymentMode = 'TS'
					AND (EachFundUH.Transactiontype IS NULL OR EachFundUH.RefType IS NULL OR EachFundUH.TDCCeffectiveDate IS NULL OR EachFundUH.UHTDCCeffectiveDate IS NULL OR EachFundUH.SettlementMethod IS NULL)
					AND Processed IS NULL;
					Dbg('Number of Rows updated in TDCCUPDATETEMPTBL_CUSTOM@4=>'||SQL%ROWCOUNT);
					
					--when OldSubPaymentMode was not 'TS'. To ensure all txns of TDCCUPDATETEMPTBL_CUSTOM are covered.
					UPDATE TDCCUPDATETEMPTBL_CUSTOM
					SET NEWSUBPAYMENTMODE = OLDSUBPAYMENTMODE
					,PROCESSED = 'Y'
					WHERE FundID = EachFundUH.FundID
					AND UnitholderID = EachFundUH.UnitholderID
					AND OldSubPaymentMode <> 'TS'
					AND (EachFundUH.Transactiontype IS NULL OR EachFundUH.RefType IS NULL OR EachFundUH.TDCCeffectiveDate IS NULL OR EachFundUH.UHTDCCeffectiveDate IS NULL OR EachFundUH.SettlementMethod IS NULL)
					AND Processed IS NULL;
					Dbg('Number of Rows updated in TDCCUPDATETEMPTBL_CUSTOM@5=>'||SQL%ROWCOUNT);
					
				EXCEPTION
					WHEN OTHERS THEN
						Dbg('Failed when updating TDCCUPDATETEMPTBL_CUSTOM@CCC=>'||SQLERRM);		
						ROLLBACK TO TDCCTxn_Custom1;
						CONTINUE;
				END;
			END IF;
			
		END LOOP;
	END LOOP;
	
	COMMIT;
	
	--Finally going to merge with CONSOLIDATEDTXNTBL
	Dbg('Finally going to merge TDCCUPDATETEMPTBL_CUSTOM with CONSOLIDATEDTXNTBL');	
	BEGIN	
		MERGE INTO CONSOLIDATEDTXNTBL A
		USING TDCCUPDATETEMPTBL_CUSTOM TEMP
		ON (A.TRANSACTIONNUMBER = TEMP.TRANSACTIONNUMBER
		AND TEMP.OLDSUBPAYMENTMODE <> TEMP.NEWSUBPAYMENTMODE
		AND TEMP.PROCESSED = 'Y')
		WHEN MATCHED THEN
			UPDATE SET SUBPAYMENTMODE = NEWSUBPAYMENTMODE;
		Dbg('Number of Rows Updated in CONSOLIDATEDTXNTBL=>'||SQL%ROWCOUNT);
	EXCEPTION
	WHEN OTHERS THEN
		Dbg('Failed when updating CONSOLIDATEDTXNTBL=>'||SQLERRM);
		ROLLBACK;
	END;
	
	--Lets put everything into a history table on daily run as TDCCUPDATETEMPTBL_CUSTOM gets deleted before every run
	Dbg('Inserting into TDCCUPDATEHISTTBL_CUSTOM');	
	BEGIN
		INSERT INTO TDCCUPDATEHISTTBL_CUSTOM
		SELECT a.*, SYSDATE FROM TDCCUPDATETEMPTBL_CUSTOM a
		WHERE a.KEYSTRING = ipKeyString;
	EXCEPTION
		WHEN OTHERS THEN
			Dbg('Failed when inserting into TDCCUPDATEHISTTBL_CUSTOM=>'||SQLERRM);
			ROLLBACK;
	END;
	Dbg('spTDCCUpdForTxn_h_custom run completed for Appdate=>'||ipAppDate||' and Keystring=>'||ipKeyString);
	
	COMMIT;	
	
EXCEPTION
	WHEN OTHERS THEN
		ROLLBACK;
		Dbg('----Error in WHEN OTHERS-----' || SQLERRM);
		spInsertResultTbl('I-FAIL', '', SUBSTR(SQLERRM, 1, 150), 'spTDCCUpdForTxn_h_custom', ipKeystring, '20043');
		RETURN;
END spTDCCUpdForTxn_h_custom;
/