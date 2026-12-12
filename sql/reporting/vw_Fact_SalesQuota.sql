/*
  vw_Fact_SalesQuota.sql
  Sales quota fact. Grain: [Employee Key] x [Quota Quarter Start] (one quota per employee per calendar quarter).
  NORMALIZATION  Source quota dates fall 0 to 4 days before a quarter start (and the source quarter labels follow the
           raw date, giving two "2011 Q3" rows and no Q2). Each date maps to the NEAREST calendar quarter start. A date
           more than 7 days from a quarter start, or two rows landing on the same employee and quarter, raises a
           conversion error instead of returning a wrong quota. Source dates and labels are kept for reconciliation.
  Calendar quarters coincide with the July-June fiscal quarters.
  No allocation to product, territory or reseller: the source holds no such grain. Currency and revenue basis of the
  quota are not stated by the source (docs/data-discovery.md section 13).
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
CREATE OR ALTER VIEW reporting.vw_Fact_SalesQuota
AS
WITH Src AS
(
    SELECT q.EmployeeKey, q.SalesAmountQuota, q.DateKey, q.CalendarYear, q.CalendarQuarter, CAST(q.[Date] AS date) AS SourceDate
    FROM AdventureWorksDW2025.dbo.FactSalesQuota AS q
),
Nearest AS
(
    SELECT s.*,
           CASE WHEN DATEDIFF(DAY, b.QuarterStart, s.SourceDate) <= DATEDIFF(DAY, s.SourceDate, DATEADD(QUARTER, 1, b.QuarterStart))
                THEN b.QuarterStart ELSE DATEADD(QUARTER, 1, b.QuarterStart) END AS NearestStart
    FROM Src AS s
    CROSS APPLY (SELECT DATEFROMPARTS(YEAR(s.SourceDate), (DATEPART(QUARTER, s.SourceDate) - 1) * 3 + 1, 1) AS QuarterStart) AS b
),
Checked AS
(
    SELECT n.*, DATEDIFF(DAY, n.NearestStart, n.SourceDate) AS OffsetDays,
           COUNT(*) OVER (PARTITION BY n.EmployeeKey, n.NearestStart) AS RowsInQuarter
    FROM Nearest AS n
)
SELECT
    c.EmployeeKey                                                                    AS [Employee Key],
    CASE WHEN ABS(c.OffsetDays) > 7 THEN DATEADD(DAY, CAST(CONCAT(N'Quota date more than 7 days from a quarter start: ', CONVERT(char(10), c.SourceDate, 23)) AS int), c.NearestStart)
         WHEN c.RowsInQuarter > 1 THEN DATEADD(DAY, CAST(CONCAT(N'Duplicate quota for employee and quarter: ', c.EmployeeKey) AS int), c.NearestStart)
         ELSE c.NearestStart END                                                     AS [Quota Quarter Start],
    EOMONTH(c.NearestStart, 2)                                                       AS [Quota Quarter End],
    CAST(c.SalesAmountQuota AS decimal(19,4))                                        AS [Sales Amount Quota],
    c.SourceDate                                                                     AS [Source Quota Date],
    c.DateKey                                                                        AS [Source Quota Date Key],
    CAST(c.CalendarYear AS int)                                                      AS [Source Calendar Year],
    CAST(c.CalendarQuarter AS int)                                                   AS [Source Calendar Quarter],
    c.OffsetDays                                                                     AS [Date Offset Days]
/*@INTO*/
FROM Checked AS c;
GO
