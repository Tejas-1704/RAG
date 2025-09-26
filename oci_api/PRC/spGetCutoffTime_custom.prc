-- Navtika : HSBC : TAO : Extended Cut-Off Time Changes: GDTA-13231 : 13-MAR-2025 : Starts
CREATE OR REPLACE PROCEDURE spGetCutoffTime_custom (
    pkfundid           IN FundDemographicsTbl.FundId%TYPE,
    pkTransactionType  IN SpecificFundPriceDateSetuptbl.TransactionType%TYPE,
    pkIntermediaryType IN FundIntermediaCutOffTbl_Custom.INTERMEDIARYTYPE%TYPE,
    pkUHId             IN UnitHolderTbl.UnitHolderId%TYPE,
    ttxndate           IN SysParamTbl.DateToday%TYPE,
    tcutofftime        OUT FundIntermediaCutOffTbl_Custom.CUTOFFTIMEINMINS%TYPE
) AS
/*****************************************************************************
** This source is part of the Oracle FLEXCUBE Investor Servicing Software Product.
** Copyright © 2015  Oracle and/or its affiliates.  All rights reserved.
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
****************************************************************************
*/
/*
** Procedure Name       : spGetCutoffTime_custom
** Description          : 
*****************************************************************************/

BEGIN
    BEGIN
        -- First query
        SELECT MIN(CUTOFFTIMEINMINS)
          INTO tcutofftime
          FROM FundIntermediaCutOffTbl_Custom
         WHERE FUNDID = pkfundid
           AND CUTOFFLEVEL = 'FN'
           AND TRANSACTIONTYPE = pkTransactionType
           AND Auth_stat = 'A'
           AND INTERMEDIARYTYPE = pkIntermediaryType
           AND INTERMEDIARYID IN (
               SELECT DISTINCT ENTITYID
                 FROM UHINTERMEDIARYTBL
                WHERE UnitHolderID = pkUHId
                  AND DefaultIntermediary <> 0)
           AND RECORD_STAT = 'O';

        -- If tcutofftime is NULL, move to second query
        IF tcutofftime IS NULL THEN
            SELECT MIN(CUTOFFTIMEINMINS)
              INTO tcutofftime
              FROM FundIntermediaCutOffTbl_Custom
             WHERE FUNDID = (
                   SELECT FundFamily
                     FROM FundDemographicsTbl
                    WHERE FundID = pkfundid 
                      AND RuleEffectiveDate = (
                          SELECT MAX(RuleEffectiveDate)
                            FROM FundDemographicsTbl
                           WHERE FundID = pkfundid 
                             AND RuleEffectiveDate <= ttxndate
                             AND ONCE_AUTH = 'Y' 
                             AND RECORD_STAT = 'O'))
               AND CUTOFFLEVEL = 'FF'
               AND TRANSACTIONTYPE = pkTransactionType
               AND Auth_stat = 'A'
               AND INTERMEDIARYTYPE = pkIntermediaryType
               AND INTERMEDIARYID IN (
                   SELECT DISTINCT ENTITYID
                     FROM UHINTERMEDIARYTBL
                    WHERE UnitHolderID = pkUHId
                      AND DefaultIntermediary <> 0)
               AND RECORD_STAT = 'O';

            -- If tcutofftime is STILL NULL, move to third query
            IF tcutofftime IS NULL THEN
                SELECT MIN(CUTOFFTIMEINMINS)
                  INTO tcutofftime
                  FROM FundIntermediaCutOffTbl_Custom
                 WHERE FUNDID = (
                       SELECT ManagementCompany
                         FROM FUNDCUSTOMINFOTBL_CUSTOM
                        WHERE FundID = pkfundid 
                          AND RuleEffectiveDate = (
                              SELECT MAX(RuleEffectiveDate)
                                FROM FundDemographicsTbl
                               WHERE FundID = pkfundid 
                                 AND RuleEffectiveDate <= ttxndate
                                 AND ONCE_AUTH = 'Y' 
                                 AND RECORD_STAT = 'O'))
                   AND CUTOFFLEVEL = 'F'
                   AND TRANSACTIONTYPE = pkTransactionType
                   AND Auth_stat = 'A'
                   AND INTERMEDIARYTYPE = pkIntermediaryType
				   --GDTA-15337 ::TAO PROD CHANGES :: SHAJI :: 30-MAY-2025 :: START
				   AND INTERMEDIARYID IN (
					   SELECT DISTINCT ENTITYID
						 FROM UHINTERMEDIARYTBL
						WHERE UnitHolderID = pkUHId
						  AND DefaultIntermediary <> 0)				   
                   --GDTA-15337 ::TAO PROD CHANGES :: SHAJI :: 30-MAY-2025 :: END
				   AND RECORD_STAT = 'O';

                IF tcutofftime IS NULL THEN
                    tcutofftime := 0;
                END IF;
            END IF;
        END IF;
    END;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        tcutofftime := 0;
	--GDTA-15337 ::TAO PROD CHANGES :: SHAJI :: 30-MAY-2025 :: START
    WHEN OTHERS THEN
        tcutofftime := 0;
	--GDTA-15337 ::TAO PROD CHANGES :: SHAJI :: 30-MAY-2025 :: END	
END spGetCutoffTime_custom;
-- Navtika : HSBC : TAO : Extended Cut-Off Time Changes: GDTA-13231 : 13-MAR-2025 : Ends