CREATE OR REPLACE PROCEDURE spTempLoadCalculations_Custom
(
 ipKeyString				IN			spResultTbl.KeyString%TYPE
 ,ipTransactionNumber		IN      	ConsolidatedTxnTbl.TransactionNumber%TYPE	DEFAULT NULL
 ,ipAppDate            		IN      	ConsolidatedTxnTbl.DateAlloted%TYPE
 ,ipTxnTime            		IN      	INTEGER		DEFAULT  0
 ,opErrorCode          		IN OUT  	spResultTbl.ErrorCode%TYPE
 ,opErrorMsg           		IN OUT  	spResultTbl.Description%TYPE
 ,ipModuleID            	IN      	VARCHAR2
 ,ipInsertAllocTempTbl		IN      	INTEGER		DEFAULT 0
)
IS
/*------------------------------------------------------------------------------------------
** This source is part of the Oracle FLEXCUBE Investor Servicing Software Product.
** Copyright © 2016  Oracle and/or its affiliates.  All rights reserved.
**
** No part of this work may be reproduced, stored in a retrieval system,
** adopted or transmitted in any form or by any means, electronic, mechanical, photographic,
** graphic, optic recording or otherwise, translated in any language or computer language,
** without the prior written permission of Oracle and/or its affiliates.
**
**
** Oracle Financial Services Software Limited.
** Oracle Park, Off Western Express Highway,
** Goregaon (East),
** Mumbai - 400 063, India.
------------------------------------------------------------------------------------------
** Created By	: Sathiss
** Created On	: 28-Nov-2016
** Reason		: HSBC J2EE upgrade
** Release		: FCIS_12.3.0.0$HSBCHK_R2
** Purpose		: this proc will be invoked from pkgExtensibility_Custom.sfpostTempLoadCalculations and will be used to process temp allocation for 02-PS txn
**
*** Change Log History *****************
** Last Modified By			:
** Last Modified On			: 
** Last Modified Reason		: 
*****************************************************************************/
	
	tTransactionType		ConsolidatedTxnTempTbl.TransactionType%TYPE;
	tRefType				ConsolidatedTxnTempTbl.RefType%TYPE;

	PROCEDURE Dbg (p_msg VARCHAR2)
	IS
		l_Msg     VARCHAR2 (32767);
	BEGIN
		l_Msg := 'spTempLoadCalculations_Custom => ' || p_Msg;
		Debug.Pr_Debug ('UT', l_Msg);
	END Dbg;
	
BEGIN
	Dbg ('inside spTempLoadCalculations_Custom');
	-- checking whether 03-PS txn or not, if yes then continue else not required
	SELECT	TransactionType, RefType
	INTO	tTransactionType, tRefType
	FROM 	ConsolidatedTxnTempTbl
	WHERE	KeyString = ipKeyString;
	IF tTransactionType = '03' AND tRefType = 'PS' THEN
		/*************************************************************************/
		-- 1. taking BACK UP of existing records
		/*************************************************************************/
		-- taking back up as spTempLoadCalculations will delete records from AllocationTempTbl
		INSERT 	INTO AllocTempTbl_Custom
		SELECT	*
		FROM 	AllocationTempTbl
		WHERE	KeyString = ipKeyString;
		Dbg ('no of rows inserted : ' || SQL%ROWCOUNT);
		
		--GDTA-15885 :: Sanjay Ajit :: 30-Jun-2025 :: Starts
		INSERT 	INTO AllocTempTbl_C_Custom
		SELECT	*
		FROM 	AllocationTempTbl_Custom
		WHERE	KeyString = ipKeyString;
		Dbg ('no of rows inserted into AllocTempTbl_C_Custom: ' || SQL%ROWCOUNT);
		--GDTA-15885 :: Sanjay Ajit :: 30-Jun-2025 :: Ends
		
		-- taking back up as modifying transaction type and fund id from ConsolidatedTxnTempTbl
		INSERT 	INTO ConsTxnTempTbl_Custom
		SELECT	*
		FROM 	ConsolidatedTxnTempTbl
		WHERE	KeyString = ipKeyString;

		INSERT 	INTO CriteriaTempTbl_Custom
		SELECT	*
		FROM 	CriteriaTempTbl
		WHERE	KeyString = ipKeyString;
		
		Dbg ('no of rows inserted from : CriteriaTempTbl : ' || SQL%ROWCOUNT);
		Dbg ('ipKeyString : ' || ipKeyString);

		/*************************************************************************/
		-- 2. Calling Temp Load Calc
		/*************************************************************************/
		-- changing transaction type and fund id as temp alloc has to happen for 02-PS txn
		UPDATE	ConsolidatedTxnTempTbl
		SET		TransactionType	= '02',
				FundID			= SubscriptionFundID
		WHERE	KeyString 		= ipKeyString;		

		-- calling temp load calc to do temp allotment for 02-PS txn
		spTempLoadCalculations
		(
		 ipKeyString
		 ,NULL
		 ,ipAppDate
		 ,ipTxnTime
		 ,opErrorCode
		 ,opErrorMsg
		 ,ipModuleID
		);

		/*************************************************************************/
		-- 3. putting back to old records in addition to the current records
		/*************************************************************************/
		-- inserting old record back to ConsolidatedTxnTempTbl and AllocationTempTbl
		DELETE	FROM ConsolidatedTxnTempTbl
		WHERE	KeyString = ipKeyString;

		INSERT 	INTO ConsolidatedTxnTempTbl
		SELECT	*
		FROM 	ConsTxnTempTbl_Custom
		WHERE	KeyString = ipKeyString;

		INSERT 	INTO AllocationTempTbl
		SELECT	*
		FROM 	AllocTempTbl_Custom
		WHERE	KeyString = ipKeyString;
		
		--GDTA-15885 :: Sanjay Ajit :: 30-Jun-2025 :: Starts
		INSERT 	INTO AllocationTempTbl_Custom
		SELECT	*
		FROM 	AllocTempTbl_C_Custom
		WHERE	KeyString = ipKeyString;
		Dbg ('no of rows inserted into AllocationTempTbl_Custom: ' || SQL%ROWCOUNT);
		--GDTA-15885 :: Sanjay Ajit :: 30-Jun-2025 :: Ends
		
		-- inserting current record along with existing record as Out fund has to displayed first
		INSERT 	INTO CriteriaTempTbl_Custom
		SELECT	*
		FROM 	CriteriaTempTbl
		WHERE	KeyString = ipKeyString;

		DELETE	FROM CriteriaTempTbl
		WHERE	KeyString = ipKeyString;

		INSERT 	INTO CriteriaTempTbl
		SELECT	*
		FROM 	CriteriaTempTbl_Custom
		WHERE	KeyString = ipKeyString;
	END IF;
EXCEPTION
	WHEN OTHERS THEN
		Dbg ('error in when others of spTempLoadCalculations_Custom');
		Dbg ('Err : ' || SQLERRM);
		opErrorCode := 'E-SQLERR';
		opErrorMsg	:= SQLERRM;
END spTempLoadCalculations_Custom;
/
