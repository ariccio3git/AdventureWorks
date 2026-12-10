/*
  90_asof03_apply_temporary_cutoff.sql
  PURPOSE  Validation test ASOF-03 only: temporarily make 2013-10-31 the active reporting cutoff, keeping
           history. ALWAYS follow with 91_asof03_restore_cutoff.sql. Not part of the deployment sequence.
  CONTEXT  AdventureWorks_Reporting. Needs explicit approval for each run. Refresh the model afterwards.
  GUARD    Runs only when the single active cutoff is the approved 2013-11-30.
*/
USE [AdventureWorks_Reporting];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
IF DB_NAME() <> N'AdventureWorks_Reporting'
BEGIN
    RAISERROR(N'Wrong database context. Aborting.', 16, 1);
    RETURN;
END
IF (SELECT COUNT(*) FROM config.ReportingCutoff WHERE IsActive = 1) <> 1
   OR NOT EXISTS (SELECT 1 FROM config.ReportingCutoff WHERE IsActive = 1 AND CutoffDate = '20131130' AND ApprovalStatus = 'Approved')
BEGIN
    RAISERROR(N'The active cutoff is not the approved 2013-11-30. Nothing was changed.', 16, 1);
    RETURN;
END

BEGIN TRANSACTION;
    UPDATE config.ReportingCutoff
    SET IsActive = 0, ApprovalStatus = 'Superseded', SupersededDate = CAST(SYSUTCDATETIME() AS date)
    WHERE IsActive = 1 AND CutoffDate = '20131130';

    INSERT INTO config.ReportingCutoff (CutoffDate, ApprovalStatus, ApprovedDate, ApprovalReference, Rationale, IsActive)
    VALUES ('20131031', 'Approved', CAST(SYSUTCDATETIME() AS date), N'ASOF-03 temporary validation cutoff (docs/validation.md section 9.9)',
            N'Temporary test value to prove the model default follows an approved cutoff change after refresh. Not a business reporting decision.', 1);
COMMIT TRANSACTION;

SELECT ReportingCutoffId, CutoffDate, ApprovalStatus, IsActive, SupersededDate FROM config.ReportingCutoff ORDER BY ReportingCutoffId;
GO
