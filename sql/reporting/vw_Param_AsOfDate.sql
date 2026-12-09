/*
  vw_Param_AsOfDate.sql
  Selectable As Of Dates: every date up to the active cutoff, flagged per approved date profile (Executive Overview: month-ends from its earliest selectable date). Depends on vw_Dim_Date and config tables. Returns no rows if there is not exactly one active cutoff (CFG-01).
  CONTEXT  AdventureWorks_Reporting. Source access: SELECT only, three-part names.
*/
USE [AdventureWorks_Reporting];
GO
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
IF DB_NAME() <> N'AdventureWorks_Reporting'
BEGIN
    RAISERROR(N'Wrong database context. Aborting: later batches will not execute.', 16, 1);
    SET NOEXEC ON;
END
GO
CREATE OR ALTER VIEW reporting.vw_Param_AsOfDate
AS
SELECT
    d.[Date]                                                    AS [As Of Date],
    d.[Is Month End]                                            AS [Is Month End],
    CAST(CASE WHEN d.[Date] = c.CutoffDate THEN 1 ELSE 0 END AS bit) AS [Is Reporting Cutoff],
    CAST(CASE WHEN p.ProfileCode IS NOT NULL
               AND d.[Date] >= p.EarliestSelectableDate
               AND (p.SelectionGranularity = N'Day' OR d.[Is Month End] = 1)
              THEN 1 ELSE 0 END AS bit)                         AS [Executive Overview Selectable]
FROM reporting.vw_Dim_Date AS d
INNER JOIN config.ReportingCutoff AS c ON c.IsActive = 1 AND d.[Date] <= c.CutoffDate
LEFT JOIN config.DateSelectionProfile AS p ON p.ProfileCode = N'ExecutiveOverview' AND p.ApprovalStatus = N'Approved';
GO
