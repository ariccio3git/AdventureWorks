/*
  vw_Fact_CustomerSnapshot.sql
  Point-in-time Internet customer state at each month-end. Grain: [Customer Key] (consumer, vw_Dim_Customer encoding)
  x [Snapshot Date] (calendar month-end). Semi-additive: aggregate one snapshot date at a time, never across dates.
  POPULATION  A consumer appears at a month-end only once observed, i.e. with a first recorded Internet order on or
           before that date, and then at every later month-end (inactive customers included).
  DATES    Month-ends from EOMONTH(active Internet coverage start) (2011-01-31) to the active reporting cutoff
           (2013-11-30); orders after the cutoff are excluded. Orders before the first snapshot (2010-12-29..31) count
           towards the to-date values. No active cutoff (or more than one) or no active Internet coverage row: no rows.
  NO FUTURE LEAKAGE  Every to-date value is a running window (ROWS UNBOUNDED PRECEDING) over a customer x month spine,
           so a snapshot uses only orders on or before its own date. The territory is carried forward from the latest
           order on or before the snapshot ([V] constant per customer in the source).
  VALUE DECILE  NTILE(10) over the whole observed Internet population at each snapshot date, independently per date,
           ordered by Net Sales To Date descending then Customer Key ascending (deterministic ties). 1 = highest.
           Filters (territory, country) select members; they never redefine decile membership.
  BANDS    Recency, frequency and inactivity come from active config.CustomerThreshold rows. A value matching no band,
           or more than one, raises a conversion error instead of returning a wrong band.
  Net Sales = SalesAmount; Gross Profit = SalesAmount - TotalProductCost (standard cost), as in the shared model.
  CONTEXT  AdventureWorks_Reporting. Source access: SELECT only, three-part names. Depends on vw_Dim_Date and config.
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
CREATE OR ALTER VIEW reporting.vw_Fact_CustomerSnapshot
AS
WITH Cutoff AS
(
    SELECT MAX(c.CutoffDate) AS CutoffDate FROM config.ReportingCutoff AS c WHERE c.IsActive = 1 HAVING COUNT(*) = 1
),
Coverage AS
(
    SELECT MAX(b.CoverageStartDate) AS CoverageStartDate FROM config.CoverageBoundary AS b
    WHERE b.SalesChannel = 'Internet' AND b.IsActive = 1 HAVING COUNT(*) = 1
),
OrderHeader AS
(
    SELECT
        CAST(f.CustomerKey AS bigint) * 2                                              AS CustomerKey,
        f.SalesOrderNumber,
        CAST(f.OrderDate AS date)                                                      AS OrderDate,
        f.SalesTerritoryKey,
        SUM(CAST(f.SalesAmount AS decimal(19,4)))                                      AS NetSales,
        SUM(CAST(f.SalesAmount AS decimal(19,4)) - CAST(f.TotalProductCost AS decimal(19,4))) AS GrossProfit
    FROM AdventureWorksDW2025.dbo.FactInternetSales AS f
    CROSS JOIN Cutoff AS c
    WHERE CAST(f.OrderDate AS date) <= c.CutoffDate
    GROUP BY f.CustomerKey, f.SalesOrderNumber, CAST(f.OrderDate AS date), f.SalesTerritoryKey
),
CustomerMonth AS
(
    SELECT
        x.CustomerKey, EOMONTH(x.OrderDate) AS MonthEnd,
        COUNT(*) AS Orders, SUM(x.NetSales) AS NetSales, SUM(x.GrossProfit) AS GrossProfit,
        MIN(x.OrderDate) AS FirstOrderDate, MAX(x.OrderDate) AS LastOrderDate,
        MAX(CASE WHEN x.LatestInMonth = 1 THEN x.SalesTerritoryKey END) AS LastTerritoryKey
    FROM (
        SELECT oh.*, ROW_NUMBER() OVER (PARTITION BY oh.CustomerKey, EOMONTH(oh.OrderDate)
                                        ORDER BY oh.OrderDate DESC, oh.SalesOrderNumber DESC) AS LatestInMonth
        FROM OrderHeader AS oh
    ) AS x
    GROUP BY x.CustomerKey, EOMONTH(x.OrderDate)
),
MonthEnds AS
(
    SELECT d.[Date] AS MonthEnd
    FROM reporting.vw_Dim_Date AS d
    CROSS JOIN Cutoff AS c
    WHERE d.[Is Month End] = 1 AND d.[Date] <= c.CutoffDate
),
Spine AS
(
    SELECT f.CustomerKey, me.MonthEnd
    FROM (SELECT CustomerKey, MIN(MonthEnd) AS FirstMonthEnd FROM CustomerMonth GROUP BY CustomerKey) AS f
    INNER JOIN MonthEnds AS me ON me.MonthEnd >= f.FirstMonthEnd
),
Running AS
(
    SELECT
        sp.CustomerKey, sp.MonthEnd, cm.LastTerritoryKey,
        SUM(cm.Orders)            OVER (PARTITION BY sp.CustomerKey ORDER BY sp.MonthEnd ROWS UNBOUNDED PRECEDING) AS OrdersToDate,
        SUM(cm.NetSales)          OVER (PARTITION BY sp.CustomerKey ORDER BY sp.MonthEnd ROWS UNBOUNDED PRECEDING) AS NetSalesToDate,
        SUM(cm.GrossProfit)       OVER (PARTITION BY sp.CustomerKey ORDER BY sp.MonthEnd ROWS UNBOUNDED PRECEDING) AS GrossProfitToDate,
        MIN(cm.FirstOrderDate)    OVER (PARTITION BY sp.CustomerKey ORDER BY sp.MonthEnd ROWS UNBOUNDED PRECEDING) AS FirstOrderDate,
        MAX(cm.LastOrderDate)     OVER (PARTITION BY sp.CustomerKey ORDER BY sp.MonthEnd ROWS UNBOUNDED PRECEDING) AS LastOrderDate,
        COUNT(cm.LastTerritoryKey) OVER (PARTITION BY sp.CustomerKey ORDER BY sp.MonthEnd ROWS UNBOUNDED PRECEDING) AS TerritoryGroup
    FROM Spine AS sp
    LEFT JOIN CustomerMonth AS cm ON cm.CustomerKey = sp.CustomerKey AND cm.MonthEnd = sp.MonthEnd
),
Carried AS
(
    -- Carry the latest known territory forward: each group starts at a month with orders and holds one non-null value.
    -- Must run before the coverage filter below (window functions are evaluated after WHERE), so customers whose only
    -- earlier orders precede the first snapshot (December 2010) keep their territory.
    SELECT r.*, MAX(r.LastTerritoryKey) OVER (PARTITION BY r.CustomerKey, r.TerritoryGroup) AS SalesTerritoryKey
    FROM Running AS r
),
Observed AS
(
    SELECT c.*
    FROM Carried AS c
    CROSS JOIN Coverage AS cv
    WHERE c.MonthEnd >= EOMONTH(cv.CoverageStartDate)
)
SELECT
    o.MonthEnd                                                                          AS [Snapshot Date],
    o.CustomerKey                                                                       AS [Customer Key],
    o.SalesTerritoryKey                                                                 AS [Sales Territory Key],
    o.FirstOrderDate                                                                    AS [First Observed Order Date],
    YEAR(o.FirstOrderDate)                                                              AS [First Observed Year],
    CAST(CASE WHEN EOMONTH(o.FirstOrderDate) = o.MonthEnd THEN 1 ELSE 0 END AS bit)     AS [Is First Observed In Month],
    o.LastOrderDate                                                                     AS [Last Order Date],
    CAST(o.OrdersToDate AS int)                                                         AS [Orders To Date],
    CAST(o.NetSalesToDate AS decimal(19,4))                                             AS [Net Sales To Date],
    CAST(o.GrossProfitToDate AS decimal(19,4))                                          AS [Gross Profit To Date],
    DATEDIFF(DAY, o.LastOrderDate, o.MonthEnd)                                          AS [Days Since Last Order],
    DATEDIFF(DAY, o.FirstOrderDate, o.MonthEnd)                                         AS [Days Since First Observed Order],
    CAST(CASE WHEN rb.RowsFound <> 1 THEN CAST(CAST(CONCAT(N'Recency band match count ', rb.RowsFound, N' for days ', DATEDIFF(DAY, o.LastOrderDate, o.MonthEnd)) AS int) AS nvarchar(40))
              ELSE rb.BandLabel END AS nvarchar(40))                                   AS [Recency Band],
    rb.SortOrder                                                                        AS [Recency Band Sort],
    CAST(CASE WHEN fb.RowsFound <> 1 THEN CAST(CAST(CONCAT(N'Frequency band match count ', fb.RowsFound, N' for orders ', o.OrdersToDate) AS int) AS nvarchar(40))
              ELSE fb.BandLabel END AS nvarchar(40))                                   AS [Frequency Band],
    fb.SortOrder                                                                        AS [Frequency Band Sort],
    CAST(CASE WHEN ib.RowsFound <> 1 THEN CAST(N'Missing or duplicate active Inactivity threshold' AS int)
              WHEN DATEDIFF(DAY, o.LastOrderDate, o.MonthEnd) >= ib.LowerBound THEN 1 ELSE 0 END AS bit) AS [Is Inactive],
    CAST(NTILE(10) OVER (PARTITION BY o.MonthEnd ORDER BY o.NetSalesToDate DESC, o.CustomerKey ASC) AS tinyint) AS [Value Decile]
FROM Observed AS o
OUTER APPLY (
    SELECT COUNT(*) AS RowsFound, MIN(t.BandLabel) AS BandLabel, MIN(t.SortOrder) AS SortOrder
    FROM config.CustomerThreshold AS t
    WHERE t.ThresholdType = 'RecencyBand' AND t.IsActive = 1
      AND DATEDIFF(DAY, o.LastOrderDate, o.MonthEnd) BETWEEN t.LowerBound AND COALESCE(t.UpperBound, 2147483647)
) AS rb
OUTER APPLY (
    SELECT COUNT(*) AS RowsFound, MIN(t.BandLabel) AS BandLabel, MIN(t.SortOrder) AS SortOrder
    FROM config.CustomerThreshold AS t
    WHERE t.ThresholdType = 'FrequencyBand' AND t.IsActive = 1
      AND o.OrdersToDate BETWEEN t.LowerBound AND COALESCE(t.UpperBound, 2147483647)
) AS fb
OUTER APPLY (
    SELECT COUNT(*) AS RowsFound, MIN(t.LowerBound) AS LowerBound
    FROM config.CustomerThreshold AS t
    WHERE t.ThresholdType = 'Inactivity' AND t.IsActive = 1
) AS ib;
GO
