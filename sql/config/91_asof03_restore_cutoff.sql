/*
  91_asof03_restore_cutoff.sql
  PURPOSE  Reverse 90_asof03_apply_temporary_cutoff.sql: reactivate the approved 2013-11-30 row with its
           original values and keep the temporary row as inactive, superseded history. Nothing is deleted.
  CONTEXT  AdventureWorks_Reporting. Refresh the model afterwards.
  GUARD    Runs only when the single active cutoff is the temporary ASOF-03 row.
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
IF NOT EXISTS (SELECT 1 FROM config.ReportingCutoff WHERE IsActive = 1 AND CutoffDate = '20131031' AND ApprovalReference LIKE N'ASOF-03 temporary%')
BEGIN
    RAISERROR(N'The active cutoff is not the temporary ASOF-03 row. Nothing was changed.', 16, 1);
    RETURN;
END

BEGIN TRANSACTION;
    UPDATE config.ReportingCutoff
    SET IsActive = 0, ApprovalStatus = 'Superseded', SupersededDate = CAST(SYSUTCDATETIME() AS date)
    WHERE IsActive = 1 AND CutoffDate = '20131031' AND ApprovalReference LIKE N'ASOF-03 temporary%';

    UPDATE config.ReportingCutoff
    SET IsActive = 1, ApprovalStatus = 'Approved', SupersededDate = NULL
    WHERE CutoffDate = '20131130';

    IF @@ROWCOUNT <> 1
        THROW 50001, N'Expected exactly one 2013-11-30 row to restore.', 1;
COMMIT TRANSACTION;

SELECT ReportingCutoffId, CutoffDate, ApprovalStatus, IsActive, SupersededDate FROM config.ReportingCutoff ORDER BY ReportingCutoffId;
GO
