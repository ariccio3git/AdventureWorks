/*
  102_customer_completion_oracle.sql   (Step 28.5: Customer Analytics completion)
  Independent oracle for the Customer Analytics page visuals that 101 does not cover. Compared with the model by
  dax/validation/run_customer_completion_checks.ps1. Output: one "Key|Value" line per expected value.
  INDEPENDENCE  Reads only the original warehouse tables (AdventureWorksDW2025.dbo.FactInternetSales,
           DimSalesTerritory). Does not use the reporting views or config tables.
    TREND   trailing 12 calendar months ending at the as-of month: per month, distinct Internet customers with an order
            in the month (Active), New = first observed order on/after the month start, Returning = before it
    COHORT  Active per month split by the calendar year of the customer's first observed order
    CELL    snapshot customers, Net Sales and Gross Profit to Date per recency band x frequency band, with row,
            column and grand totals (recency 0-90, 91-180, 181-365, over 365 days; frequency 1, 2, 3+ orders)
  Cases: as-of 2013-11-30 (approved cutoff) and 2013-06-30 (historical); all territories and Australia.
  First observed order = the customer's earliest recorded Internet order (records start 2010-12-29); the scope
  filters which orders make a customer active, never the first observed date.
  CONTEXT  Any database; SELECT only, three-part names. Creates temp tables only.
*/
SET NOCOUNT ON;
DECLARE @cutoff date = '2013-11-30';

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

CREATE TABLE #asof (AsOf date);
INSERT #asof VALUES ('2013-06-30'), ('2013-11-30');
CREATE TABLE #scope (Scope varchar(20), Country nvarchar(50));
INSERT #scope VALUES ('All', NULL), ('Australia', N'Australia');
CREATE TABLE #out (K varchar(200), V varchar(60));

-- ---- Trend and cohort ---------------------------------------------------------------------------
-- Active customer-months in the trailing 12 months of each as-of date, per scope
SELECT DISTINCT a.AsOf, sc.Scope, DATEFROMPARTS(YEAR(o.OrderDate), MONTH(o.OrderDate), 1) AS MonthStart, o.CustomerKey
INTO #cm
FROM #asof AS a
JOIN #o AS o ON o.OrderDate > EOMONTH(a.AsOf, -12) AND o.OrderDate <= a.AsOf
CROSS JOIN #scope AS sc
WHERE sc.Country IS NULL OR o.Country = sc.Country;

INSERT #out
SELECT CONCAT('TREND|', CONVERT(char(10), AsOf, 120), '|', Scope, '|', CONVERT(char(7), MonthStart, 120), '|', m.Name), m.V
FROM (
    SELECT c.AsOf, c.Scope, c.MonthStart, COUNT(*) AS Active,
           SUM(CASE WHEN fr.FirstDate >= c.MonthStart THEN 1 ELSE 0 END) AS New,
           SUM(CASE WHEN fr.FirstDate <  c.MonthStart THEN 1 ELSE 0 END) AS Returning
    FROM #cm AS c JOIN #first AS fr ON fr.CustomerKey = c.CustomerKey
    GROUP BY c.AsOf, c.Scope, c.MonthStart
) AS t
CROSS APPLY (VALUES ('Active', CAST(Active AS varchar(60))), ('New', CAST(New AS varchar(60))),
                    ('Returning', CAST(Returning AS varchar(60)))) AS m(Name, V);

INSERT #out
SELECT CONCAT('COHORT|', CONVERT(char(10), c.AsOf, 120), '|', c.Scope, '|', CONVERT(char(7), c.MonthStart, 120), '|', YEAR(fr.FirstDate)),
       CAST(COUNT(*) AS varchar(60))
FROM #cm AS c JOIN #first AS fr ON fr.CustomerKey = c.CustomerKey
GROUP BY c.AsOf, c.Scope, c.MonthStart, YEAR(fr.FirstDate);

-- ---- Lifecycle cells ----------------------------------------------------------------------------
SELECT a.AsOf, o.CustomerKey, MAX(o.Country) AS Country, COUNT(*) AS Orders,
       SUM(o.NetSales) AS NS, SUM(o.GrossProfit) AS GP, DATEDIFF(DAY, MAX(o.OrderDate), a.AsOf) AS DaysSince
INTO #state
FROM #asof AS a JOIN #o AS o ON o.OrderDate <= a.AsOf
GROUP BY a.AsOf, o.CustomerKey;

INSERT #out
SELECT CONCAT('CELL|', CONVERT(char(10), AsOf, 120), '|', Scope, '|', ISNULL(Recency, 'Total'), '|', ISNULL(Frequency, 'Total'), '|', m.Name), m.V
FROM (
    SELECT AsOf, Scope, Recency, Frequency, COUNT(*) AS N, SUM(NS) AS NS, SUM(GP) AS GP
    FROM (
        SELECT s.AsOf, sc.Scope,
               CASE WHEN DaysSince <= 90 THEN '0-90 days' WHEN DaysSince <= 180 THEN '91-180 days'
                    WHEN DaysSince <= 365 THEN '181-365 days' ELSE 'Over 365 days' END AS Recency,
               CASE WHEN Orders = 1 THEN '1 order' WHEN Orders = 2 THEN '2 orders' ELSE '3+ orders' END AS Frequency,
               s.NS, s.GP
        FROM #state AS s CROSS JOIN #scope AS sc
        WHERE sc.Country IS NULL OR s.Country = sc.Country
    ) AS x
    GROUP BY GROUPING SETS ((AsOf, Scope, Recency, Frequency), (AsOf, Scope, Recency), (AsOf, Scope, Frequency), (AsOf, Scope))
) AS g
CROSS APPLY (VALUES ('Customers', CAST(N AS varchar(60))), ('Net Sales', CAST(NS AS varchar(60))),
                    ('Gross Profit', CAST(GP AS varchar(60)))) AS m(Name, V);

SELECT CONCAT(K, '|', ISNULL(V, '')) FROM #out ORDER BY K;
