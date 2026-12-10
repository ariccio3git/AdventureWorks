/*
  61_affected_flag_filter_validation.sql
  PURPOSE  1) Validate Standard Product Cost, Active Resellers and Active Consumers against the
              hypothetical attribution of the four suspected displaced reseller postings.
           2) Test whether "unaffected" results hold under product category and territory filters.
  CONTEXT  AdventureWorksDW2025, original warehouse tables. READ-ONLY: SELECT and tempdb temp tables.
           Source transaction dates are never altered.
  SCOPE    The PY windows crossed by a posting (see 60_comparability_prerequisites.sql).
*/
SET NOCOUNT ON;
SET ANSI_WARNINGS OFF;

SELECT x.Channel, x.OrderDate,
       CASE WHEN x.Channel = 'Reseller' AND x.OrderDate IN ('20110301','20110501','20110701','20110801')
            THEN DATEADD(day, -1, x.OrderDate) ELSE x.OrderDate END AS AdjDate,
       x.OrderNo, x.Entity, x.Qty, x.Sales, x.Cost,
       pc.EnglishProductCategoryName AS Category, t.SalesTerritoryRegion AS Region, t.SalesTerritoryCountry AS Country
INTO #s
FROM (
    SELECT 'Internet' AS Channel, CAST(OrderDate AS date) AS OrderDate, SalesOrderNumber AS OrderNo, CustomerKey AS Entity,
           OrderQuantity AS Qty, SalesAmount AS Sales, TotalProductCost AS Cost, ProductKey, SalesTerritoryKey
    FROM dbo.FactInternetSales
    UNION ALL
    SELECT 'Reseller', CAST(OrderDate AS date), SalesOrderNumber, ResellerKey, OrderQuantity, SalesAmount, TotalProductCost, ProductKey, SalesTerritoryKey
    FROM dbo.FactResellerSales
) x
JOIN dbo.DimProduct p ON p.ProductKey = x.ProductKey
LEFT JOIN dbo.DimProductSubcategory sc ON sc.ProductSubcategoryKey = p.ProductSubcategoryKey
LEFT JOIN dbo.DimProductCategory pc ON pc.ProductCategoryKey = sc.ProductCategoryKey
JOIN dbo.DimSalesTerritory t ON t.SalesTerritoryKey = x.SalesTerritoryKey;

CREATE TABLE #w (Id int IDENTITY, Period varchar(10), StartDate date, EndDate date);
-- Matrix PY windows: fiscal YTD at 2012-12-31..2013-06-30, R12M at the four affected month-ends
INSERT #w (Period, StartDate, EndDate)
SELECT 'YTD-Fis', '20110701', EOMONTH('20111231', n) FROM (VALUES (0),(1),(2),(3),(4),(5),(6)) v(n)
UNION ALL
SELECT 'R12M', DATEADD(day, 1, EOMONTH(d, -12)), d FROM (VALUES (CAST('20120229' AS date)), ('20120430'), ('20120630'), ('20120731')) v(d);
-- PY trend points
INSERT #w (Period, StartDate, EndDate)
SELECT 'Month', DATEFROMPARTS(2011, m, 1), EOMONTH(DATEFROMPARTS(2011, m, 1)) FROM (VALUES (2),(3),(4),(5),(6),(7),(8)) v(m)
UNION ALL
SELECT 'Cum-Cal', '20110101', EOMONTH(DATEFROMPARTS(2011, m, 1)) FROM (VALUES (2),(4),(6),(7)) v(m)
UNION ALL
SELECT 'Cum-Fis', '20110701', EOMONTH('20110731', n) FROM (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11)) v(n);

SELECT w.Id, sc.Scope, f.FilterType, f.FilterValue, ver.Ver,
       SUM(s.Sales) AS NetSales,
       SUM(s.Sales - s.Cost) AS GrossProfit,
       CAST(SUM(s.Sales - s.Cost) AS float) / NULLIF(CAST(SUM(s.Sales) AS float), 0) AS MarginPct,
       COUNT(DISTINCT s.OrderNo) AS Orders,
       SUM(s.Qty) AS Units,
       COUNT(DISTINCT CASE WHEN s.Channel = 'Internet' THEN s.Entity END)
         + COUNT(DISTINCT CASE WHEN s.Channel = 'Reseller' THEN s.Entity END) AS Customers,
       SUM(s.Cost) AS StdCost,
       COUNT(DISTINCT CASE WHEN s.Channel = 'Reseller' THEN s.Entity END) AS Resellers,
       COUNT(DISTINCT CASE WHEN s.Channel = 'Internet' THEN s.Entity END) AS Consumers
INTO #r
FROM #w w
CROSS JOIN (VALUES ('Reseller'), ('Combined')) sc (Scope)
CROSS JOIN (VALUES ('Rec'), ('Adj')) ver (Ver)
JOIN #s s ON (sc.Scope = 'Combined' OR s.Channel = sc.Scope)
         AND CASE ver.Ver WHEN 'Rec' THEN s.OrderDate ELSE s.AdjDate END BETWEEN w.StartDate AND w.EndDate
CROSS APPLY (VALUES ('None', N'(all)'), ('Category', s.Category), ('Region', s.Region), ('Country', s.Country)) f (FilterType, FilterValue)
GROUP BY w.Id, sc.Scope, f.FilterType, f.FilterValue, ver.Ver
OPTION (RECOMPILE);

-- One row per window x scope x filter x metric. Blank on one side only counts as changed;
-- a zero distinct count is treated as blank, matching the model.
SELECT k.Id, k.Scope, k.FilterType, k.FilterValue, m.Metric, m.Rec, m.Adj,
       CASE WHEN m.Rec IS NULL AND m.Adj IS NULL THEN 0
            WHEN m.Rec IS NULL OR m.Adj IS NULL THEN 1
            WHEN ABS(m.Rec - m.Adj) > m.Tol THEN 1 ELSE 0 END AS Changed
INTO #c
FROM (SELECT DISTINCT Id, Scope, FilterType, FilterValue FROM #r) k
LEFT JOIN #r a ON a.Id = k.Id AND a.Scope = k.Scope AND a.FilterType = k.FilterType AND a.FilterValue = k.FilterValue AND a.Ver = 'Rec'
LEFT JOIN #r b ON b.Id = k.Id AND b.Scope = k.Scope AND b.FilterType = k.FilterType AND b.FilterValue = k.FilterValue AND b.Ver = 'Adj'
CROSS APPLY (VALUES
    ('1 Net Sales',             CAST(a.NetSales AS float),    CAST(b.NetSales AS float),    CAST(0.00005 AS float)),
    ('2 Gross Profit',          CAST(a.GrossProfit AS float), CAST(b.GrossProfit AS float), 0.00005),
    ('3 Gross Margin %',        a.MarginPct,                  b.MarginPct,                  1e-9),
    ('4 Orders',                a.Orders,                     b.Orders,                     0),
    ('5 Units Sold',            a.Units,                      b.Units,                      0),
    ('6 Active Customers',      NULLIF(a.Customers, 0),        NULLIF(b.Customers, 0),        0),
    ('7 Standard Product Cost', CAST(a.StdCost AS float),     CAST(b.StdCost AS float),     0.00005),
    ('8 Active Resellers',      NULLIF(a.Resellers, 0),        NULLIF(b.Resellers, 0),        0),
    ('9 Active Consumers',      NULLIF(a.Consumers, 0),        NULLIF(b.Consumers, 0),        0)
) m (Metric, Rec, Adj, Tol);

PRINT '=== C1. Unfiltered: crossed windows and changed windows per metric';
SELECT Metric, Scope, COUNT(*) AS Windows, SUM(Changed) AS Changed, COUNT(*) - SUM(Changed) AS Unchanged
FROM #c WHERE FilterType = 'None' GROUP BY Metric, Scope ORDER BY Metric, Scope;

PRINT '=== C2. The two windows where Active Customers is unchanged unfiltered: filtered results';
SELECT w.Period, w.StartDate, w.EndDate, c.Scope, c.FilterType, COUNT(*) AS Contexts, SUM(c.Changed) AS Changed
FROM #c c JOIN #w w ON w.Id = c.Id
WHERE c.Metric = '6 Active Customers'
  AND ((w.Period = 'R12M' AND w.EndDate = '20120229') OR (w.Period = 'Cum-Cal' AND w.EndDate = '20110731'))
GROUP BY w.Period, w.StartDate, w.EndDate, c.Scope, c.FilterType
ORDER BY w.Period, c.Scope, c.FilterType;

PRINT '=== C3. All crossed windows, filtered contexts with data: how often is a flagged metric unchanged';
SELECT Metric, COUNT(*) AS FilteredContexts, SUM(Changed) AS Changed, COUNT(*) - SUM(Changed) AS Unchanged
FROM #c WHERE FilterType <> 'None' GROUP BY Metric ORDER BY Metric;

PRINT '=== C4. Detail: C2 contexts';
SELECT w.Period, w.EndDate, c.Scope, c.FilterType, c.FilterValue, CAST(c.Rec AS int) AS Recorded, CAST(c.Adj AS int) AS Adjusted, c.Changed
FROM #c c JOIN #w w ON w.Id = c.Id
WHERE c.Metric = '6 Active Customers'
  AND ((w.Period = 'R12M' AND w.EndDate = '20120229') OR (w.Period = 'Cum-Cal' AND w.EndDate = '20110731'))
ORDER BY w.Period, c.Scope, c.FilterType, c.FilterValue;

PRINT '=== C5. Detail: all contexts';
SELECT w.Period, w.StartDate, w.EndDate, c.Scope, c.FilterType, c.FilterValue, c.Metric,
       CAST(c.Rec AS decimal(19,6)) AS Recorded, CAST(c.Adj AS decimal(19,6)) AS Adjusted, c.Changed
FROM #c c JOIN #w w ON w.Id = c.Id
ORDER BY w.Period, w.EndDate, c.Scope, c.FilterType, c.FilterValue, c.Metric;
