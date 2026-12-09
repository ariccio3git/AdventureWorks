/*
  vw_Dim_Date.sql
  Date dimension, daily grain, 2005-01-01 to 2014-12-31 (full source range). All calendar, fiscal and week attributes are derived here; source FiscalYear and weekday columns are not used. Fiscal year July-June named for its ending year; week Monday-Sunday. Month and weekday names use fixed English text (language-independent).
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
CREATE OR ALTER VIEW reporting.vw_Dim_Date
AS
SELECT
    b.d                                                          AS [Date],
    CONVERT(int, CONVERT(char(8), b.d, 112))                     AS [Date Key],
    b.cy                                                         AS [Calendar Year],
    b.cq                                                         AS [Calendar Quarter Number],
    CONCAT(N'Q', b.cq)                                           AS [Calendar Quarter],
    CONCAT(N'CY', b.cy, N' Q', b.cq)                             AS [Calendar Year Quarter],
    b.m                                                          AS [Month Number],
    b.mn                                                         AS [Month Name],
    CONCAT(LEFT(b.mn, 3), N' ', b.cy)                            AS [Month Year],
    b.cy * 100 + b.m                                             AS [Month Year Sort],
    DAY(b.d)                                                     AS [Day of Month],
    EOMONTH(b.d)                                                 AS [Month End Date],
    CAST(CASE WHEN b.d = EOMONTH(b.d) THEN 1 ELSE 0 END AS bit)  AS [Is Month End],
    f.fy                                                         AS [Fiscal Year Number],
    CONCAT(N'FY', f.fy)                                          AS [Fiscal Year],
    f.fq                                                         AS [Fiscal Quarter Number],
    CONCAT(N'Q', f.fq)                                           AS [Fiscal Quarter],
    CONCAT(N'FY', f.fy, N' Q', f.fq)                             AS [Fiscal Year Quarter],
    f.fp                                                         AS [Fiscal Period Number],
    CONCAT(N'P', RIGHT(CONCAT(N'0', f.fp), 2))                   AS [Fiscal Period],
    DATEFROMPARTS(f.fy - 1, 7, 1)                                AS [Fiscal Year Start],
    w.wd                                                         AS [Weekday Number],
    CHOOSE(w.wd, N'Monday', N'Tuesday', N'Wednesday', N'Thursday', N'Friday', N'Saturday', N'Sunday') AS [Weekday],
    DATEADD(DAY, 1 - w.wd, b.d)                                  AS [Week Start Date],
    DATEADD(DAY, 7 - w.wd, b.d)                                  AS [Week End Date]
FROM AdventureWorksDW2025.dbo.DimDate AS s
CROSS APPLY (SELECT d  = s.FullDateAlternateKey,
                    cy = YEAR(s.FullDateAlternateKey),
                    m  = MONTH(s.FullDateAlternateKey),
                    cq = DATEPART(QUARTER, s.FullDateAlternateKey),
                    mn = CHOOSE(MONTH(s.FullDateAlternateKey), N'January', N'February', N'March', N'April', N'May', N'June',
                                N'July', N'August', N'September', N'October', N'November', N'December')) AS b
CROSS APPLY (SELECT fy = b.cy + CASE WHEN b.m >= 7 THEN 1 ELSE 0 END,
                    fp = (b.m + 5) % 12 + 1,
                    fq = ((b.m + 5) % 12) / 3 + 1) AS f
CROSS APPLY (SELECT wd = DATEDIFF(DAY, CAST('19000101' AS date), b.d) % 7 + 1) AS w;  -- 1900-01-01 was a Monday
GO
