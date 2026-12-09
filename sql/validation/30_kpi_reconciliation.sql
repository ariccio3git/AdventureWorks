/*
  30_kpi_reconciliation.sql
  PURPOSE  Independent reconciliation of the six primary KPIs (Net Sales, Gross Profit, Gross Margin %,
           Orders, Units Sold, Active Customers) between the ORIGINAL AdventureWorksDW2025 fact tables
           (Expected: own fiscal-year logic, channel-qualified keys) and the reporting views (Actual).
           Compared at every cell of: channel x calendar year, calendar year, channel x fiscal year,
           fiscal year, channel, and all data. Distinct counts are recomputed at every grouping, never summed.
  CONTEXT  AdventureWorks_Reporting. Read-only.
  RUN      sqlcmd -S localhost -E -C -b -W -d AdventureWorks_Reporting -i sql/validation/30_kpi_reconciliation.sql
  TOLERANCE amounts exact to 0.0001; Gross Margin % exact to 6 decimals.
*/
SET NOCOUNT ON;
IF DB_NAME() <> N'AdventureWorks_Reporting'
BEGIN
    RAISERROR(N'Run this script in AdventureWorks_Reporting (use -d). Aborting.', 16, 1);
    SET NOEXEC ON;
END
GO
SELECT s.* INTO #Src FROM (
    SELECT g.ch, g.cy, g.fy,
           SUM(CAST(g.SalesAmount AS decimal(19,4))) AS NetSales, SUM(CAST(g.TotalProductCost AS decimal(19,4))) AS Cost,
           SUM(CAST(g.OrderQuantity AS bigint)) AS Units, COUNT(DISTINCT g.OrderId) AS Orders, COUNT(DISTINCT g.EntityId) AS Customers,
           GROUPING_ID(g.ch, g.cy, g.fy) AS gid
    FROM (
        SELECT 1 AS ch, YEAR(OrderDate) AS cy, YEAR(DATEADD(MONTH, 6, OrderDate)) AS fy, SalesAmount, TotalProductCost, OrderQuantity,
               CONCAT('1|', SalesOrderNumber) AS OrderId, CONCAT('C|', CustomerKey) AS EntityId
        FROM AdventureWorksDW2025.dbo.FactInternetSales
        UNION ALL
        SELECT 2, YEAR(OrderDate), YEAR(DATEADD(MONTH, 6, OrderDate)), SalesAmount, TotalProductCost, OrderQuantity,
               CONCAT('2|', SalesOrderNumber), CONCAT('R|', ResellerKey)
        FROM AdventureWorksDW2025.dbo.FactResellerSales
    ) AS g
    GROUP BY GROUPING SETS ((g.ch, g.cy), (g.cy), (g.ch, g.fy), (g.fy), (g.ch), ())
) AS s;

SELECT v.* INTO #Rpt FROM (
    SELECT g.ch, g.cy, g.fy,
           SUM(CAST(g.[Sales Amount] AS decimal(19,4))) AS NetSales, SUM(CAST(g.[Total Product Cost] AS decimal(19,4))) AS Cost,
           SUM(CAST(g.[Order Quantity] AS bigint)) AS Units, COUNT(DISTINCT g.[Order Key]) AS Orders, COUNT(DISTINCT g.[Customer Key]) AS Customers,
           GROUPING_ID(g.ch, g.cy, g.fy) AS gid
    FROM (
        SELECT f.[Sales Channel Key] AS ch, YEAR(f.[Order Date]) AS cy, d.[Fiscal Year Number] AS fy,
               f.[Sales Amount], f.[Total Product Cost], f.[Order Quantity], f.[Order Key], f.[Customer Key]
        FROM reporting.vw_Fact_Sales AS f JOIN reporting.vw_Dim_Date AS d ON d.[Date] = f.[Order Date]
    ) AS g
    GROUP BY GROUPING SETS ((g.ch, g.cy), (g.cy), (g.ch, g.fy), (g.fy), (g.ch), ())
) AS v;
GO
-- Part 1: mismatching cells per KPI (every grouping cell; a cell missing on either side counts as a mismatch)
WITH j AS (
    SELECT COALESCE(s.gid, r.gid) AS gid,
           s.NetSales AS sNS, r.NetSales AS rNS, s.Cost AS sC, r.Cost AS rC, s.Units AS sU, r.Units AS rU, s.Orders AS sO, r.Orders AS rO, s.Customers AS sK, r.Customers AS rK,
           CASE WHEN s.NetSales = 0 THEN NULL ELSE CAST((s.NetSales - s.Cost) / s.NetSales AS decimal(19,6)) END AS sGM,
           CASE WHEN r.NetSales = 0 THEN NULL ELSE CAST((r.NetSales - r.Cost) / r.NetSales AS decimal(19,6)) END AS rGM,
           CASE WHEN s.gid IS NULL OR r.gid IS NULL THEN 1 ELSE 0 END AS missing
    FROM #Src s FULL JOIN #Rpt r
      ON r.gid = s.gid AND ISNULL(r.ch, 0) = ISNULL(s.ch, 0) AND ISNULL(r.cy, 0) = ISNULL(s.cy, 0) AND ISNULL(r.fy, 0) = ISNULL(s.fy, 0))
SELECT 'KPI-RECON' AS TestId, k.Kpi AS [Check], '0' AS Expected, CONVERT(varchar(20), k.Mismatches) AS Actual,
       CASE WHEN k.Mismatches = 0 THEN 'PASS' ELSE 'FAIL' END AS Result, CONVERT(varchar(20), (SELECT COUNT(*) FROM j)) AS CellsCompared
FROM (
    SELECT 'Net Sales' AS Kpi, SUM(CASE WHEN missing = 1 OR sNS <> rNS THEN 1 ELSE 0 END) AS Mismatches FROM j
    UNION ALL SELECT 'Gross Profit',     SUM(CASE WHEN missing = 1 OR (sNS - sC) <> (rNS - rC) THEN 1 ELSE 0 END) FROM j
    UNION ALL SELECT 'Gross Margin %',   SUM(CASE WHEN missing = 1 OR ISNULL(sGM, -999) <> ISNULL(rGM, -999) THEN 1 ELSE 0 END) FROM j
    UNION ALL SELECT 'Orders',           SUM(CASE WHEN missing = 1 OR sO <> rO THEN 1 ELSE 0 END) FROM j
    UNION ALL SELECT 'Units Sold',       SUM(CASE WHEN missing = 1 OR sU <> rU THEN 1 ELSE 0 END) FROM j
    UNION ALL SELECT 'Active Customers', SUM(CASE WHEN missing = 1 OR sK <> rK THEN 1 ELSE 0 END) FROM j
) AS k;

-- Part 2: headline values (channel x all data), source vs reporting, side by side
SELECT CASE s.ch WHEN 1 THEN 'Internet' WHEN 2 THEN 'Reseller' ELSE 'All channels' END AS Channel,
       s.NetSales AS [Net Sales (src)], r.NetSales AS [Net Sales (rpt)],
       s.NetSales - s.Cost AS [Gross Profit (src)], r.NetSales - r.Cost AS [Gross Profit (rpt)],
       CAST((s.NetSales - s.Cost) / s.NetSales AS decimal(19,6)) AS [GM % (src)], CAST((r.NetSales - r.Cost) / r.NetSales AS decimal(19,6)) AS [GM % (rpt)],
       s.Orders AS [Orders (src)], r.Orders AS [Orders (rpt)], s.Units AS [Units (src)], r.Units AS [Units (rpt)],
       s.Customers AS [Active Cust (src)], r.Customers AS [Active Cust (rpt)]
FROM #Src s JOIN #Rpt r ON r.gid = s.gid AND ISNULL(r.ch, 0) = ISNULL(s.ch, 0) AND r.cy IS NULL AND s.cy IS NULL AND r.fy IS NULL AND s.fy IS NULL
WHERE s.gid IN (7, 3)  -- () and (ch)
ORDER BY s.ch;
GO
