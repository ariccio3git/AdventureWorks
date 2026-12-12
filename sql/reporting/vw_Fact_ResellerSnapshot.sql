/*
  vw_Fact_ResellerSnapshot.sql
  Point-in-time reseller account state at each month-end. Grain: [Customer Key] (reseller, vw_Dim_Customer encoding) x
  [Snapshot Date] (calendar month-end). Semi-additive: aggregate one snapshot date at a time, never across dates.
  POPULATION  A reseller appears at a month-end only once observed, i.e. with a first recorded order on or before that
           date, and then at every later month-end. First observed is not confirmed acquisition.
  DATES    Month-ends from EOMONTH(active Reseller coverage start) (2011-01-31) to the active reporting cutoff; orders
           after the cutoff are excluded. Orders before the first snapshot count towards the to-date and trailing values.
           No active cutoff (or more than one) or no active Reseller coverage row: no rows.
  NO FUTURE LEAKAGE  Every value uses only orders on or before the snapshot date (running windows over a contiguous
           reseller x month spine).
  OBSERVED OWNER  [Observed Owner Employee Key] and [Sales Territory Key] come from the latest order on or before the
           snapshot; among orders on the same date the highest SalesOrderNumber wins. This is INFERRED from sales, not a
           formal account assignment, and differs from the credited representative on each sale (Fact_Sales[Employee Key]).
  STATUS   Calendar months from the last order month to the snapshot month (order in the snapshot month = 0), banded by
           config 'StatusBand'. Inactive is descriptive only, not churn.
  TREND    Trailing 12 months (T12M) Net Sales against the 12 months before, in this precedence order. Sales of zero or
           less count as no positive sales.
             New            first observed order within the T12M window
             No activity    neither window has positive sales
             Lost activity  no positive T12M sales; the prior window had them
             Resumed        positive T12M sales; the prior window had none (account observed earlier)
             Growing        T12M > prior * (100 + tolerance) / 100
             Declining      T12M < prior * (100 - tolerance) / 100
             Stable         otherwise (inclusive)
           [Is Prior Window Complete] = the prior 12 months start on or after the accepted Reseller coverage start.
           This is a point-in-time classification; it is NOT the reporting-period CY/PY growth classification.
  VALUE TIER  Accounts with positive T12M Net Sales are ranked per snapshot date over the whole observed reseller
           population, T12M descending then Customer Key ascending. The tier is set by the share of T12M sales held by
           HIGHER-ranked accounts (config 'ValueTier', lower inclusive, upper exclusive), so the crossing account takes
           the higher tier. Accounts without positive T12M sales are 'No sales'. Filters select accounts; they never
           change tier membership.
  Bands come from active config.ResellerAccountThreshold rows; a missing, duplicated or non-matching row raises a
  conversion error. Net Sales = SalesAmount; Gross Profit = SalesAmount - TotalProductCost (standard cost).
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
CREATE OR ALTER VIEW reporting.vw_Fact_ResellerSnapshot
AS
WITH Cutoff AS
(
    SELECT MAX(c.CutoffDate) AS CutoffDate FROM config.ReportingCutoff AS c WHERE c.IsActive = 1 HAVING COUNT(*) = 1
),
Coverage AS
(
    SELECT MAX(b.CoverageStartDate) AS CoverageStartDate FROM config.CoverageBoundary AS b
    WHERE b.SalesChannel = 'Reseller' AND b.IsActive = 1 HAVING COUNT(*) = 1
),
OrderHeader AS
(
    SELECT
        CAST(f.ResellerKey AS bigint) * 2 + 1                                          AS CustomerKey,
        f.SalesOrderNumber,
        CAST(f.OrderDate AS date)                                                      AS OrderDate,
        f.EmployeeKey,
        f.SalesTerritoryKey,
        SUM(CAST(f.SalesAmount AS decimal(19,4)))                                      AS NetSales,
        SUM(CAST(f.SalesAmount AS decimal(19,4)) - CAST(f.TotalProductCost AS decimal(19,4))) AS GrossProfit
    FROM AdventureWorksDW2025.dbo.FactResellerSales AS f
    CROSS JOIN Cutoff AS c
    WHERE CAST(f.OrderDate AS date) <= c.CutoffDate
    GROUP BY f.ResellerKey, f.SalesOrderNumber, CAST(f.OrderDate AS date), f.EmployeeKey, f.SalesTerritoryKey
),
CustomerMonth AS
(
    SELECT
        x.CustomerKey, EOMONTH(x.OrderDate) AS MonthEnd,
        COUNT(*) AS Orders, SUM(x.NetSales) AS NetSales, SUM(x.GrossProfit) AS GrossProfit,
        MIN(x.OrderDate) AS FirstOrderDate, MAX(x.OrderDate) AS LastOrderDate,
        MAX(CASE WHEN x.LatestInMonth = 1 THEN x.EmployeeKey END)       AS LastEmployeeKey,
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
        sp.CustomerKey, sp.MonthEnd, cm.LastEmployeeKey, cm.LastTerritoryKey,
        SUM(cm.Orders)         OVER (PARTITION BY sp.CustomerKey ORDER BY sp.MonthEnd ROWS UNBOUNDED PRECEDING) AS OrdersToDate,
        SUM(cm.NetSales)       OVER (PARTITION BY sp.CustomerKey ORDER BY sp.MonthEnd ROWS UNBOUNDED PRECEDING) AS NetSalesToDate,
        SUM(cm.GrossProfit)    OVER (PARTITION BY sp.CustomerKey ORDER BY sp.MonthEnd ROWS UNBOUNDED PRECEDING) AS GrossProfitToDate,
        MIN(cm.FirstOrderDate) OVER (PARTITION BY sp.CustomerKey ORDER BY sp.MonthEnd ROWS UNBOUNDED PRECEDING) AS FirstOrderDate,
        MAX(cm.LastOrderDate)  OVER (PARTITION BY sp.CustomerKey ORDER BY sp.MonthEnd ROWS UNBOUNDED PRECEDING) AS LastOrderDate,
        SUM(cm.Orders)         OVER (PARTITION BY sp.CustomerKey ORDER BY sp.MonthEnd ROWS BETWEEN 11 PRECEDING AND CURRENT ROW) AS OrdersT12M,
        SUM(cm.NetSales)       OVER (PARTITION BY sp.CustomerKey ORDER BY sp.MonthEnd ROWS BETWEEN 11 PRECEDING AND CURRENT ROW) AS NetSalesT12M,
        SUM(cm.GrossProfit)    OVER (PARTITION BY sp.CustomerKey ORDER BY sp.MonthEnd ROWS BETWEEN 11 PRECEDING AND CURRENT ROW) AS GrossProfitT12M,
        SUM(cm.NetSales)       OVER (PARTITION BY sp.CustomerKey ORDER BY sp.MonthEnd ROWS BETWEEN 23 PRECEDING AND 12 PRECEDING) AS NetSalesPriorT12M,
        COUNT(cm.LastEmployeeKey) OVER (PARTITION BY sp.CustomerKey ORDER BY sp.MonthEnd ROWS UNBOUNDED PRECEDING) AS OrderGroup
    FROM Spine AS sp
    LEFT JOIN CustomerMonth AS cm ON cm.CustomerKey = sp.CustomerKey AND cm.MonthEnd = sp.MonthEnd
),
Carried AS
(
    -- Carry the latest observed owner and territory forward. Must run before the coverage filter below.
    SELECT r.*,
           MAX(r.LastEmployeeKey)  OVER (PARTITION BY r.CustomerKey, r.OrderGroup) AS OwnerKey,
           MAX(r.LastTerritoryKey) OVER (PARTITION BY r.CustomerKey, r.OrderGroup) AS TerritoryKey
    FROM Running AS r
),
Observed AS
(
    SELECT
        c.CustomerKey, c.MonthEnd, c.OwnerKey, c.TerritoryKey, c.FirstOrderDate, c.LastOrderDate,
        c.OrdersToDate, c.NetSalesToDate, c.GrossProfitToDate,
        COALESCE(c.OrdersT12M, 0)                        AS OrdersT12M,
        COALESCE(c.NetSalesT12M, 0)                      AS NetSalesT12M,
        COALESCE(c.GrossProfitT12M, 0)                   AS GrossProfitT12M,
        COALESCE(c.NetSalesPriorT12M, 0)                 AS NetSalesPriorT12M,
        DATEDIFF(MONTH, c.LastOrderDate, c.MonthEnd)     AS MonthsSince,
        CASE WHEN DATEADD(DAY, 1, EOMONTH(c.MonthEnd, -24)) >= cv.CoverageStartDate THEN 1 ELSE 0 END AS PriorComplete
    FROM Carried AS c
    CROSS JOIN Coverage AS cv
    WHERE c.MonthEnd >= EOMONTH(cv.CoverageStartDate)
),
Ranked AS
(
    -- Tiers are ranked within accounts that have positive trailing sales; the rest form their own partition.
    SELECT o.*,
           SUM(o.NetSalesT12M) OVER (PARTITION BY o.MonthEnd, CASE WHEN o.NetSalesT12M > 0 THEN 1 ELSE 0 END
                                     ORDER BY o.NetSalesT12M DESC, o.CustomerKey ASC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
               - o.NetSalesT12M                                                                          AS HigherSales,
           SUM(o.NetSalesT12M) OVER (PARTITION BY o.MonthEnd, CASE WHEN o.NetSalesT12M > 0 THEN 1 ELSE 0 END) AS GroupSales
    FROM Observed AS o
),
Tolerance AS
(
    SELECT COUNT(*) AS RowsFound, MIN(t.LowerBound) AS Pct
    FROM config.ResellerAccountThreshold AS t
    WHERE t.ThresholdType = 'TrendTolerance' AND t.IsActive = 1
),
Classified AS
(
    SELECT r.*,
        CASE
            WHEN tol.RowsFound <> 1 THEN CAST(N'Missing or duplicate active TrendTolerance threshold' AS int)
            WHEN r.FirstOrderDate > EOMONTH(r.MonthEnd, -12) THEN 1
            WHEN r.NetSalesT12M <= 0 AND r.NetSalesPriorT12M <= 0 THEN 7
            WHEN r.NetSalesT12M <= 0 THEN 6
            WHEN r.NetSalesPriorT12M <= 0 THEN 2
            WHEN r.NetSalesT12M * 100 > r.NetSalesPriorT12M * (100 + tol.Pct) THEN 3
            WHEN r.NetSalesT12M * 100 < r.NetSalesPriorT12M * (100 - tol.Pct) THEN 5
            ELSE 4
        END AS TrendSort
    FROM Ranked AS r
    CROSS JOIN Tolerance AS tol
)
SELECT
    c.MonthEnd                                                                          AS [Snapshot Date],
    c.CustomerKey                                                                       AS [Customer Key],
    c.OwnerKey                                                                          AS [Observed Owner Employee Key],
    c.TerritoryKey                                                                      AS [Sales Territory Key],
    c.FirstOrderDate                                                                    AS [First Observed Order Date],
    c.LastOrderDate                                                                     AS [Last Order Date],
    CAST(CASE WHEN EOMONTH(c.FirstOrderDate) = c.MonthEnd THEN 1 ELSE 0 END AS bit)     AS [Is First Observed In Month],
    c.MonthsSince                                                                       AS [Months Since Last Order],
    CAST(CASE WHEN sb.RowsFound <> 1 THEN CAST(CAST(CONCAT(N'Status band match count ', sb.RowsFound, N' for months ', c.MonthsSince) AS int) AS nvarchar(40))
              ELSE sb.BandLabel END AS nvarchar(40))                                   AS [Account Status],
    sb.SortOrder                                                                        AS [Account Status Sort],
    CAST(c.OrdersToDate AS int)                                                         AS [Orders To Date],
    CAST(c.NetSalesToDate AS decimal(19,4))                                             AS [Net Sales To Date],
    CAST(c.GrossProfitToDate AS decimal(19,4))                                          AS [Gross Profit To Date],
    CAST(c.OrdersT12M AS int)                                                           AS [Orders T12M],
    CAST(c.NetSalesT12M AS decimal(19,4))                                               AS [Net Sales T12M],
    CAST(c.GrossProfitT12M AS decimal(19,4))                                            AS [Gross Profit T12M],
    CAST(c.NetSalesPriorT12M AS decimal(19,4))                                          AS [Net Sales Prior T12M],
    CAST(c.PriorComplete AS bit)                                                        AS [Is Prior Window Complete],
    CAST(CHOOSE(c.TrendSort, N'New', N'Resumed', N'Growing', N'Stable', N'Declining', N'Lost activity', N'No activity') AS nvarchar(20)) AS [Account Trend],
    c.TrendSort                                                                         AS [Account Trend Sort],
    CAST(CASE WHEN c.NetSalesT12M <= 0 THEN N'No sales'
              WHEN vt.RowsFound <> 1 THEN CAST(CAST(CONCAT(N'Value tier match count ', vt.RowsFound) AS int) AS nvarchar(40))
              ELSE vt.BandLabel END AS nvarchar(40))                                   AS [Value Tier],
    CASE WHEN c.NetSalesT12M <= 0 THEN 4 ELSE vt.SortOrder END                          AS [Value Tier Sort]
/*@INTO*/
FROM Classified AS c
OUTER APPLY (
    SELECT COUNT(*) AS RowsFound, MIN(t.BandLabel) AS BandLabel, MIN(t.SortOrder) AS SortOrder
    FROM config.ResellerAccountThreshold AS t
    WHERE t.ThresholdType = 'StatusBand' AND t.IsActive = 1
      AND c.MonthsSince BETWEEN t.LowerBound AND COALESCE(t.UpperBound, 2147483647)
) AS sb
OUTER APPLY (
    SELECT COUNT(*) AS RowsFound, MIN(t.BandLabel) AS BandLabel, MIN(t.SortOrder) AS SortOrder
    FROM config.ResellerAccountThreshold AS t
    WHERE t.ThresholdType = 'ValueTier' AND t.IsActive = 1
      AND c.HigherSales * 100 >= t.LowerBound * c.GroupSales
      AND (t.UpperBound IS NULL OR c.HigherSales * 100 < t.UpperBound * c.GroupSales)
) AS vt;
GO
