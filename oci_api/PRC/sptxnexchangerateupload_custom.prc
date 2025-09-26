create or replace procedure SPTXNEXCHANGERATEUPLOAD_CUSTOM
(
          ipKeyString             IN      SPRESULTTBL.KEYSTRING%Type,
          ipUserID                IN      USERPROFILETBL.USERID%Type,
          ipAgentCode             IN      AGENCYBRANCHTBL.AGENTCODE%Type,
          ipBranchCode            IN      AGENCYBRANCHTBL.BRANCHCODE%Type,
          opErrorCode             OUT     SPRESULTTBL.ERRORCODE%Type,
          opErrorMsg              OUT     SPRESULTTBL.DESCRIPTION%Type,
          ipModuleID              IN      varchar2
)

AS
          d_AppDate       Date; -- Variable to Store the Current Date
          v_Online        Sysparamtbl.OnlineStatus%Type;
          --tErrorNumber    SPResultTbl.ErrorNumber%TYPE;
          --tEventReferenceNo   EventLogTbl.EventReferenceNumber%TYPE;

CURSOR  c_TxnExRateLogData IS
    Select ProcessID, BulkClientCode, ImportFileName, Count(1) TotalRecs
    From   BULKTXNEXRATEUPLOADTBL_CUSTOM  A
    Where  Not Exists 
                     (Select 1 
                      From   BulkImportLogTbl
                      Where  ProcessID = A.ProcessID)
    Group by ProcessID,BulkClientCode,ImportFileName
    ORDER BY ProcessID;	


BEGIN

    BEGIN
        Select DateToday,
               OnlineStatus 
        into   d_AppDate,
               v_Online
        From   Sysparamtbl
        WHERE  FPKey = 'TAMF';
    EXCEPTION
        WHEN NO_DATA_FOUND 
        THEN
            opErrorCode := 'E-SQLERR';
            opErrorMsg := substr(sqlerrm,1,255);
            spInsertResultTbl(
                              opErrorCode,
                              '',
                              opErrorMsg,
                              'spFmgBulkImportWrapper',
                              ipKeyString,
                              20056);
            COMMIT;
            
            spFmgBulkErrorLog(NULL,'EXRATE',opErrorCode,opErrorMsg,'Y');
            
            RETURN;
    END;
    
   
       -- ON LINE STATUS IS NOT READY FOR UPLOAD
       IF v_Online <> 'O' 
       THEN
              RETURN;           
       END IF;
   
  
  BEGIN
       -- processing the new process ids 
       FOR  EachProcess IN c_TxnExRateLogData   
       LOOP
   
            -- logging the PROCESS ID          
            Insert into BulkImportLogtbl
            (
            IMPORTFILENAME,
            IMPORTLOGNO,
            BULKCLIENTCODE,
            AMCID,
            AGENTCODE,
            BRANCHCODE,
            IMPORTOPTION,
            USERID,
            IMPORTDATE,
            NOOFRECORDSIMPORTED,
            NOOFRECORDSREJECTED,
            PROCESSID,
            PROCESSSTATUS,
            KEYSTRING
			--FCIS_12.3.0.0.0$HSBCHK_R3 :: Transaction Excahange   :: Kamal Hotwani :: 20-feb-2017 :: Starts
			--comenting extra column only 14 column in table
        	--,SERVERDATETIME
			--FCIS_12.3.0.0.0$HSBCHK_R3 :: Transaction Excahange   :: Kamal Hotwani :: 20-feb-2017 :: end
            )
            VALUES
            (
            nvl(EachProcess.importfilename,'ExchangeRateUpload.xls'),
            1,
            nvl(EachProcess.BulkClientCode,'AAA'),
            'AAA',
            ipAgentCode,
            ipBranchCode,
            'EXRATE',
            ipUserID,
            d_AppDate,
            EachProcess.TotalRecs,
			--FCIS_14.5.0.0.0$HSBCMINT_Sprint(5.2) :: Mohit Rawat :: GLOBALTA-10051 :: 25-FEB-2022 :: Starts
			--EachProcess.TotalRecs,
		   '0',
			--FCIS_14.5.0.0.0$HSBCMINT_Sprint(5.2) :: Mohit Rawat :: GLOBALTA-10051 :: 25-FEB-2022 :: Ends
            EachProcess.ProcessID,
			--FCIS_14.4.0.0.0$HSBCHK_Sprint5.4:: GLOBALTA-10774:: Pooja Yadav :: 08-Mar-2022 ::  STARTS
			'P',-- 'I',
			--FCIS_14.4.0.0.0$HSBCHK_Sprint5.4:: GLOBALTA-10774:: Pooja Yadav :: 08-Mar-2022 ::  ENDS
            ipKeyString
			--FCIS_12.3.0.0.0$HSBCHK_R3 :: Transaction Excahange   :: Kamal Hotwani :: 20-feb-2017 :: Starts
        	--,sysdate
			--FCIS_12.3.0.0.0$HSBCHK_R3 :: Transaction Excahange   :: Kamal Hotwani :: 20-feb-2017 :: ends
            );
            Isdebug.writeline('AFter insert into bulk import log table');
        

            Isdebug.writeline('Calling pkgtxnexratebulkupload_custom.spTxnExRateUpdateProcess');
            -- calling  pkgtxnexratebulkupload_custom
            pkgtxnexratebulkupload_custom.spTxnExRateUpdateProcess(
                                                              EachProcess.ProcessID,
                                                              ipKeyString,
                                                              ipModuleID,
                                                              d_AppDate
                                                           );

            Isdebug.writeline('After calling pkgTxnExRateBulkUpload.spTxnExRateUpdateProcess');
            
            COMMIT;
      END LOOP;

EXCEPTION 
          WHEN OTHERS 
          THEN
              Isdebug.Writeline('in WHEN OTHERS EXCEPTION OF SPTXNEXCHANGERATEUPLOAD_CUSTOM EACHPROCESS CALLING'||sqlerrm);
END;

EXCEPTION
         WHEN OTHERS 
         THEN
             Isdebug.Writeline('in WHEN OTHERS EXCEPTION OF SPTXNEXCHANGERATEUPLOAD_CUSTOM'||sqlerrm);
END;
/