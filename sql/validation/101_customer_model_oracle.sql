/*
  101_customer_model_oracle.sql
  Independent oracle for the Step 28.2 Customer Analytics measures. Compared with the model by
  dax/validation/run_customer_model_checks.ps1. Output: one "Key|Value" line per expected value.
  INDEPENDENCE  Reads only the original warehouse tables (AdventureWorksDW2025.dbo.FactInternetSales,
           DimSalesTerritory). Does not use the reporting views or config tables. Windows, bands, thresholds,
           deciles and warning boundaries are literals taken from metrics.md section 9 and the approved design:
             windows   calendar MTD / YTD / R12M and fiscal YTD (fiscal year from 1 July), PY = same window a year earlier
             bands     recency 0-90, 91-180, 181-365, over 365 days; frequency 1, 2, 3+ orders; inactive = over 365 days
             decile    NTILE(10) per snapshot date over all observed Internet customers, Net Sales To Date descending,
                       ties by customer key ascending (model key = CustomerKey x 2)
             warnings  repeat history: CY or PY window starts before 2012-12-28 (Returning, Returning Share)
                       acquisition step: CY ends on/after 2013-01-28 and PY ends before it (New, Returning Share,
                       Orders per Active Customer, Net Sales per Active Customer)
                       first observed: every window (New, Returning, Returning Share)
           Orders after the approved cutoff 2013-11-30 are excluded. First observed order = the customer's earliest
           recorded Internet order (records start 2010-12-29).
  CONTEXT  Any database; SELECT only, three-part names. Creates temp tables only.
*/
SET NOCOUNT ON;
DECLARE @cutoff date = '2013-11-30';

-- Order headers (one row per Internet order)
SELECT CAST(f.CustomerKey AS bigint) * 2 AS CustomerKey, f.SalesOrderNumber, CAST(f.OrderDate AS date) AS OrderDate,
       MAX(t.SalesTerritoryCountry) AS Country,
       SUM(CAST(f.SalesAmount AS decimal(19,4))) AS NetSales,
       SUM(CAST(f.SalesAmount AS decimal(19,4)) - CAST(f.TotalProductCost AS decimal(19,4))) AS GrossProfit
INTO #o
FROM AdventureWorksDW2025.dbo.FactInternetSales AS f
JOIN AdventureWorksDW2025.dbo.DimSalesTerritory AS t ON t.SalesTerritoryKey = f.SalesTerritoryKey
WHERE CAST(f.OrderDate AS date) <= @cutoff
GROUP BY f.CustomerKey, f.SalesOrderNumber, CAST(f.OrderDate AS date);

SELECT CustomerKey, MIN(OrderDate) AS FirstDate INTO #first FROM #o GROUP BY CustomerKey;

-- ---- Flow windows (literal) ----------------------------------------------------------------------
CREATE TABLE #w (CaseKey varchar(40), Side char(2), StartDate date, EndDate date);
INSERT #w VALUES
 ('2013-11-30|Calendar|MTD','CY','2013-11-01','2013-11-30'),('2013-11-30|Calendar|MTD','PY','2012-11-01','2012-11-30'),
 ('2013-11-30|Calendar|YTD','CY','2013-01-01','2013-11-30'),('2013-11-30|Calendar|YTD','PY','2012-01-01','2012-11-30'),
 ('2013-11-30|Calendar|R12M','CY','2012-12-01','2013-11-30'),('2013-11-30|Calendar|R12M','PY','2011-12-01','2012-11-30'),
 ('2013-11-30|Fiscal|YTD','CY','2013-07-01','2013-11-30'),('2013-11-30|Fiscal|YTD','PY','2012-07-01','2012-11-30'),
 ('2013-06-30|Calendar|MTD','CY','2013-06-01','2013-06-30'),('2013-06-30|Calendar|MTD','PY','2012-06-01','2012-06-30'),
 ('2013-06-30|Calendar|YTD','CY','2013-01-01','2013-06-30'),('2013-06-30|Calendar|YTD','PY','2012-01-01','2012-06-30'),
 ('2013-06-30|Calendar|R12M','CY','2012-07-01','2013-06-30'),('2013-06-30|Calendar|R12M','PY','2011-07-01','2012-06-30'),
 ('2013-01-31|Calendar|MTD','CY','2013-01-01','2013-01-31'),('2013-01-31|Calendar|MTD','PY','2012-01-01','2012-01-31'),
 ('2013-01-31|Calendar|YTD','CY','2013-01-01','2013-01-31'),('2013-01-31|Calendar|YTD','PY','2012-01-01','2012-01-31'),
 ('2013-01-31|Calendar|R12M','CY','2012-02-01','2013-01-31'),('2013-01-31|Calendar|R12M','PY','2011-02-01','2012-01-31'),
 ('2012-12-31|Calendar|MTD','CY','2012-12-01','2012-12-31'),('2012-12-31|Calendar|MTD','PY','2011-12-01','2011-12-31'),
 ('2012-12-31|Calendar|YTD','CY','2012-01-01','2012-12-31'),('2012-12-31|Calendar|YTD','PY','2011-01-01','2011-12-31'),
 ('2012-12-31|Calendar|R12M','CY','2012-01-01','2012-12-31'),('2012-12-31|Calendar|R12M','PY','2011-01-01','2011-12-31');

CREATE TABLE #scope (Scope varchar(20), Country nvarchar(50));
INSERT #scope VALUES ('All', NULL), ('Australia', N'Australia'), ('United States', N'United States');

CREATE TABLE #out (K varchar(200), V varchar(60));

-- Window dates
INSERT #out SELECT CONCAT('WIN|', CaseKey, '|', Side, '|Start'), CONVERT(char(10), StartDate, 120) FROM #w;
INSERT #out SELECT CONCAT('WIN|', CaseKey, '|', Side, '|End'), CONVERT(char(10), EndDate, 120) FROM #w;

-- Flow values per case, side and territory scope (territory scope at the cutoff YTD case only)
;WITH x AS (
    SELECT w.CaseKey, w.Side, s.Scope, o.CustomerKey, o.SalesOrderNumber, o.NetSales, fi.FirstDate, w.StartDate
    FROM #w AS w CROSS JOIN #scope AS s
    JOIN #o AS o ON o.OrderDate BETWEEN w.StartDate AND w.EndDate AND (s.Country IS NULL OR o.Country = s.Country)
    JOIN #first AS fi ON fi.CustomerKey = o.CustomerKey
    WHERE s.Scope = 'All' OR w.CaseKey = '2013-11-30|Calendar|YTD'
), agg AS (
    SELECT CaseKey, Side, Scope,
           COUNT(DISTINCT CustomerKey) AS Active,
           COUNT(DISTINCT CASE WHEN FirstDate >= StartDate THEN CustomerKey END) AS New,
           COUNT(DISTINCT CASE WHEN FirstDate <  StartDate THEN CustomerKey END) AS Returning,
           COUNT(DISTINCT SalesOrderNumber) AS Orders,
           SUM(NetSales) AS NetSales
    FROM x GROUP BY CaseKey, Side, Scope
)
INSERT #out
SELECT CONCAT('FLOW|', CaseKey, '|', Scope, '|', Side, '|', m.Name), m.V
FROM agg
CROSS APPLY (VALUES
    ('Active Consumers', CAST(Active AS varchar(60))),
    ('New Customers', CAST(NULLIF(New, 0) AS varchar(60))),
    -- Step 28.4a: Returning Customers is 0 (not blank) when consumers are active but none is returning
    ('Returning Customers', CAST(Returning AS varchar(60))),
    ('Returning Customer Share %', CONVERT(varchar(60), CAST(Returning AS float) / Active, 3)),
    ('Orders per Active Customer', CONVERT(varchar(60), CAST(Orders AS float) / Active, 3)),
    ('Net Sales per Active Customer', CONVERT(varchar(60), CAST(NetSales AS float) / Active, 3))
) AS m(Name, V);

-- Expected new-rule warnings per case and metric (1 = message present)
;WITH c AS (
    SELECT cy.CaseKey, cy.StartDate AS CyStart, cy.EndDate AS CyEnd, py.StartDate AS PyStart, py.EndDate AS PyEnd
    FROM #w AS cy JOIN #w AS py ON py.CaseKey = cy.CaseKey AND py.Side = 'PY' WHERE cy.Side = 'CY'
), r AS (
    SELECT CaseKey,
           CASE WHEN CyStart < '2012-12-28' OR PyStart < '2012-12-28' THEN 1 ELSE 0 END AS RepeatHistory,
           CASE WHEN CyEnd >= '2013-01-28' AND PyEnd < '2013-01-28' THEN 1 ELSE 0 END AS AcquisitionStep
    FROM c
)
INSERT #out
SELECT CONCAT('WARN|', r.CaseKey, '|', m.Metric, '|', m.Code), CAST(m.Fires AS varchar(1))
FROM r CROSS APPLY (VALUES
    ('Active Consumers', 'REPEAT', 0), ('Active Consumers', 'ACQ', 0), ('Active Consumers', 'FIRST', 0),
    ('New Customers', 'REPEAT', 0), ('New Customers', 'ACQ', r.AcquisitionStep), ('New Customers', 'FIRST', 1),
    ('Returning Customers', 'REPEAT', r.RepeatHistory), ('Returning Customers', 'ACQ', 0), ('Returning Customers', 'FIRST', 1),
    ('Returning Customer Share %', 'REPEAT', r.RepeatHistory), ('Returning Customer Share %', 'ACQ', r.AcquisitionStep), ('Returning Customer Share %', 'FIRST', 1),
    ('Orders per Active Customer', 'REPEAT', 0), ('Orders per Active Customer', 'ACQ', r.AcquisitionStep), ('Orders per Active Customer', 'FIRST', 0),
    ('Net Sales per Active Customer', 'REPEAT', 0), ('Net Sales per Active Customer', 'ACQ', r.AcquisitionStep), ('Net Sales per Active Customer', 'FIRST', 0)
) AS m(Metric, Code, Fires);

-- ---- Same-day multiple orders ----------------------------------------------------------------------
-- Customers whose first observed date has two or more orders; the lowest such key is tested in a Daily window.
SELECT o.CustomerKey, o.OrderDate, COUNT(*) AS Orders
INTO #sameday
FROM #o AS o JOIN #first AS fi ON fi.CustomerKey = o.CustomerKey AND fi.FirstDate = o.OrderDate
GROUP BY o.CustomerKey, o.OrderDate HAVING COUNT(*) >= 2;
INSERT #out SELECT 'SAME|customers with 2+ orders on first date', CAST(COUNT(*) AS varchar(60)) FROM #sameday;
INSERT #out SELECT TOP (1) 'SAME|key', CAST(CustomerKey AS varchar(60)) FROM #sameday ORDER BY CustomerKey;
INSERT #out SELECT TOP (1) 'SAME|date', CONVERT(char(10), OrderDate, 120) FROM #sameday ORDER BY CustomerKey;
INSERT #out SELECT TOP (1) 'SAME|orders', CAST(Orders AS varchar(60)) FROM #sameday ORDER BY CustomerKey;
INSERT #out SELECT 'SAME|internet customers', CAST(COUNT(*) AS varchar(60)) FROM #first;

-- ---- Snapshot state at month-ends ----------------------------------------------------------------
CREATE TABLE #snap (SnapshotDate date);
INSERT #snap VALUES ('2011-01-31'), ('2012-12-31'), ('2013-06-30'), ('2013-11-30');

SELECT s.SnapshotDate, o.CustomerKey, MAX(o.Country) AS Country,
       COUNT(*) AS OrdersToDate, SUM(o.NetSales) AS NetSalesToDate, SUM(o.GrossProfit) AS GrossProfitToDate,
       DATEDIFF(DAY, MAX(o.OrderDate), s.SnapshotDate) AS DaysSince
INTO #state
FROM #snap AS s JOIN #o AS o ON o.OrderDate <= s.SnapshotDate
GROUP BY s.SnapshotDate, o.CustomerKey;

SELECT st.*,
       CASE WHEN DaysSince <= 90 THEN '0-90 days' WHEN DaysSince <= 180 THEN '91-180 days'
            WHEN DaysSince <= 365 THEN '181-365 days' ELSE 'Over 365 days' END AS Recency,
       CASE WHEN OrdersToDate = 1 THEN '1 order' WHEN OrdersToDate = 2 THEN '2 orders' ELSE '3+ orders' END AS Frequency,
       NTILE(10) OVER (PARTITION BY SnapshotDate ORDER BY NetSalesToDate DESC, CustomerKey ASC) AS Decile
INTO #state2 FROM #state AS st;

INSERT #out
SELECT CONCAT('SNAP|', CONVERT(char(10), SnapshotDate, 120), '|', sc.Scope, '|', m.Name), m.V
FROM (
    SELECT s.SnapshotDate, sc.Scope, COUNT(*) AS Observed, SUM(CASE WHEN DaysSince > 365 THEN 1 ELSE 0 END) AS Inactive,
           SUM(NetSalesToDate) AS NS, SUM(GrossProfitToDate) AS GP
    FROM #state2 AS s CROSS JOIN #scope AS sc
    WHERE sc.Country IS NULL OR s.Country = sc.Country
    GROUP BY s.SnapshotDate, sc.Scope
) AS a
JOIN #scope AS sc ON sc.Scope = a.Scope
CROSS APPLY (VALUES
    ('Observed Customers', CAST(Observed AS varchar(60))),
    ('Inactive Customers', CAST(Inactive AS varchar(60))),
    ('Observed Net Sales to Date', CAST(NS AS varchar(60))),
    ('Observed Gross Profit to Date', CAST(GP AS varchar(60)))
) AS m(Name, V);

-- Bands and deciles (all customers, and Australia with the global deciles)
INSERT #out
SELECT CONCAT('BAND|', CONVERT(char(10), SnapshotDate, 120), '|All|Recency|', Recency), CAST(COUNT(*) AS varchar(60))
FROM #state2 GROUP BY SnapshotDate, Recency;
INSERT #out
SELECT CONCAT('BAND|', CONVERT(char(10), SnapshotDate, 120), '|All|Frequency|', Frequency), CAST(COUNT(*) AS varchar(60))
FROM #state2 GROUP BY SnapshotDate, Frequency;
INSERT #out
SELECT CONCAT('DEC|', CONVERT(char(10), SnapshotDate, 120), '|', sc.Scope, '|', Decile, '|', m.Name), m.V
FROM (
    SELECT s.SnapshotDate, sc.Scope, s.Decile, COUNT(*) AS N, SUM(s.NetSalesToDate) AS NS, SUM(s.GrossProfitToDate) AS GP
    FROM #state2 AS s CROSS JOIN #scope AS sc
    WHERE (sc.Country IS NULL OR s.Country = sc.Country) AND sc.Scope IN ('All', 'Australia') AND s.SnapshotDate = '2013-11-30'
    GROUP BY s.SnapshotDate, sc.Scope, s.Decile
) AS d
JOIN #scope AS sc ON sc.Scope = d.Scope
CROSS APPLY (VALUES ('Observed Customers', CAST(N AS varchar(60))), ('Observed Net Sales to Date', CAST(NS AS varchar(60))),
                    ('Observed Gross Profit to Date', CAST(GP AS varchar(60)))) AS m(Name, V);

SELECT CONCAT(K, '|', ISNULL(V, '')) FROM #out ORDER BY K;
