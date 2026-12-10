/*
  60_comparability_prerequisites.sql
  PURPOSE  Milestone 4 prerequisites: (A) coverage boundary evidence by channel;
           (B) CMP-02: six primary KPIs, recorded versus hypothetical month attribution of the
           four suspected displaced reseller postings.
  CONTEXT  AdventureWorksDW2025, original warehouse tables. READ-ONLY: SELECT and table variables only.
           Source transaction dates are never altered; attribution exists only inside this session.
  NOTE     Hypothetical date = last day of the suspected month. Every window tested is month-aligned
           or lies outside 2011, so the day chosen within the month does not affect any result.
           Windows are those reachable at the Executive Overview month-ends 2012-12-31 to 2013-11-30.
*/
SET NOCOUNT ON;

PRINT '=== A1. Recorded transaction boundaries';
SELECT 'Internet' AS Channel, MIN(CAST(OrderDate AS date)) AS FirstOrder, MAX(CAST(OrderDate AS date)) AS LastOrder,
       COUNT(DISTINCT CAST(OrderDate AS date)) AS OrderDates FROM dbo.FactInternetSales
UNION ALL
SELECT 'Reseller', MIN(CAST(OrderDate AS date)), MAX(CAST(OrderDate AS date)), COUNT(DISTINCT CAST(OrderDate AS date)) FROM dbo.FactResellerSales;

DECLARE @s TABLE (Channel varchar(10), OrderDate date, AdjDate date, OrderNo nvarchar(20), Entity int, Qty int, Sales money, Cost money);
INSERT @s
SELECT 'Internet', CAST(OrderDate AS date), CAST(OrderDate AS date), SalesOrderNumber, CustomerKey, OrderQuantity, SalesAmount, TotalProductCost
FROM dbo.FactInternetSales
UNION ALL
SELECT 'Reseller', CAST(OrderDate AS date),
       CASE WHEN CAST(OrderDate AS date) IN ('20110301','20110501','20110701','20110801')
            THEN DATEADD(day, -1, CAST(OrderDate AS date)) ELSE CAST(OrderDate AS date) END,
       SalesOrderNumber, ResellerKey, OrderQuantity, SalesAmount, TotalProductCost
FROM dbo.FactResellerSales;

PRINT '=== A2. Monthly profile by channel';
SELECT Channel, CONVERT(char(7), OrderDate, 126) AS [Month], COUNT(DISTINCT OrderDate) AS OrderDates,
       MIN(DAY(OrderDate)) AS FirstDay, MAX(DAY(OrderDate)) AS LastDay,
       COUNT(DISTINCT OrderNo) AS Orders, COUNT(DISTINCT Entity) AS Customers, SUM(Qty) AS Units, SUM(Sales) AS NetSales
FROM @s GROUP BY Channel, CONVERT(char(7), OrderDate, 126) ORDER BY Channel, [Month];

-- Windows
DECLARE @w TABLE (Id int IDENTITY, Family varchar(20), Period varchar(12), Label date, Side char(2), StartDate date, EndDate date);

WITH a AS (
    SELECT CAST('20121231' AS date) AS d
    UNION ALL SELECT EOMONTH(d, 1) FROM a WHERE d < '20131130'
), p AS (
    SELECT d, v.Period, v.S
    FROM a CROSS APPLY (VALUES
        ('Daily',  d),
        ('WTD',    DATEADD(day, -(DATEDIFF(day, '19000101', d) % 7), d)),
        ('MTD',    DATEFROMPARTS(YEAR(d), MONTH(d), 1)),
        ('QTD',    DATEFROMPARTS(YEAR(d), (MONTH(d) - 1) / 3 * 3 + 1, 1)),
        ('YTD-Fis', DATEFROMPARTS(YEAR(d) - CASE WHEN MONTH(d) < 7 THEN 1 ELSE 0 END, 7, 1)),
        ('YTD-Cal', DATEFROMPARTS(YEAR(d), 1, 1)),
        ('R12M',   DATEADD(day, 1, EOMONTH(d, -12)))
    ) v (Period, S)
)
INSERT @w (Family, Period, Label, Side, StartDate, EndDate)
SELECT 'Matrix', Period, d, x.Side, x.S, x.E
FROM p CROSS APPLY (VALUES
    ('CY', S, d),
    ('PY', CASE WHEN Period IN ('Daily','WTD') THEN DATEADD(day, -364, S) ELSE DATEADD(year, -1, S) END,
           CASE WHEN Period IN ('Daily','WTD') THEN DATEADD(day, -364, d) ELSE EOMONTH(d, -12) END)
) x (Side, S, E);

-- PY trend points: single months of 2011, calendar-2011 cumulative, fiscal-FY2012 cumulative
WITH m AS (
    SELECT CAST('20110101' AS date) AS s
    UNION ALL SELECT DATEADD(month, 1, s) FROM m WHERE s < '20120601'
)
INSERT @w (Family, Period, Label, Side, StartDate, EndDate)
SELECT 'Trend', v.Period, EOMONTH(s), 'PY', v.S0, EOMONTH(s)
FROM m CROSS APPLY (VALUES
    ('Month',   CASE WHEN s < '20120101' THEN s END),
    ('Cum-Cal', CASE WHEN s < '20120101' THEN CAST('20110101' AS date) END),
    ('Cum-Fis', CASE WHEN s >= '20110701' THEN CAST('20110701' AS date) END)
) v (Period, S0)
WHERE v.S0 IS NOT NULL;

DECLARE @r TABLE (Id int, Scope varchar(10), Ver char(3), NetSales money, GrossProfit money, MarginPct float, Orders int, Units int, Customers int);
INSERT @r
SELECT w.Id, sc.Scope, ver.Ver,
       SUM(s.Sales), SUM(s.Sales - s.Cost), CAST(SUM(s.Sales - s.Cost) AS float) / NULLIF(CAST(SUM(s.Sales) AS float), 0),
       COUNT(DISTINCT s.OrderNo), SUM(s.Qty),
       COUNT(DISTINCT CASE WHEN s.Channel = 'Internet' THEN s.Entity END)
         + COUNT(DISTINCT CASE WHEN s.Channel = 'Reseller' THEN s.Entity END)
FROM @w w
CROSS JOIN (VALUES ('Reseller'), ('Combined')) sc (Scope)
CROSS JOIN (VALUES ('Rec'), ('Adj')) ver (Ver)
JOIN @s s ON (sc.Scope = 'Combined' OR s.Channel = sc.Scope)
         AND CASE ver.Ver WHEN 'Rec' THEN s.OrderDate ELSE s.AdjDate END BETWEEN w.StartDate AND w.EndDate
GROUP BY w.Id, sc.Scope, ver.Ver
OPTION (RECOMPILE);

DECLARE @c TABLE (Id int, Scope varchar(10), Kpi varchar(20), Recorded float, Adjusted float, Changed bit);
INSERT @c
SELECT w.Id, sc.Scope, k.Kpi, k.Rec, k.Adj,
       CASE WHEN (k.Rec IS NULL AND k.Adj IS NULL) THEN 0
            WHEN (k.Rec IS NULL OR k.Adj IS NULL) THEN 1
            WHEN ABS(k.Rec - k.Adj) > k.Tol THEN 1 ELSE 0 END
FROM @w w
CROSS JOIN (VALUES ('Reseller'), ('Combined')) sc (Scope)
LEFT JOIN @r a ON a.Id = w.Id AND a.Scope = sc.Scope AND a.Ver = 'Rec'
LEFT JOIN @r b ON b.Id = w.Id AND b.Scope = sc.Scope AND b.Ver = 'Adj'
CROSS APPLY (VALUES
    ('1 Net Sales',        CAST(a.NetSales AS float),    CAST(b.NetSales AS float),    CAST(0.00005 AS float)),
    ('2 Gross Profit',     CAST(a.GrossProfit AS float), CAST(b.GrossProfit AS float), 0.00005),
    ('3 Gross Margin %',   a.MarginPct,                  b.MarginPct,                  1e-9),
    ('4 Orders',           a.Orders,                     b.Orders,                     0),
    ('5 Units Sold',       a.Units,                      b.Units,                      0),
    ('6 Active Customers', a.Customers,                  b.Customers,                  0)
) k (Kpi, Rec, Adj, Tol);

-- Boundary predicate from architecture section 10: recorded date and suspected month on opposite sides.
DECLARE @x TABLE (Id int, Crossed bit);
INSERT @x
SELECT w.Id, CASE WHEN EXISTS (
         SELECT 1 FROM (VALUES (CAST('20110301' AS date)), ('20110501'), ('20110701'), ('20110801')) e (d)
         WHERE CASE WHEN e.d BETWEEN w.StartDate AND w.EndDate THEN 1 ELSE 0 END
            <> CASE WHEN DATEADD(day, -1, e.d) BETWEEN w.StartDate AND w.EndDate THEN 1 ELSE 0 END)
       THEN 1 ELSE 0 END
FROM @w w;

PRINT '=== B1. Summary by KPI and scope';
SELECT c.Kpi, c.Scope,
       SUM(CASE WHEN x.Crossed = 1 THEN 1 ELSE 0 END) AS CrossedWindows,
       SUM(CASE WHEN c.Changed = 1 THEN 1 ELSE 0 END) AS ChangedWindows,
       SUM(CASE WHEN x.Crossed = 1 AND c.Changed = 0 THEN 1 ELSE 0 END) AS CrossedUnchanged,
       SUM(CASE WHEN x.Crossed = 0 AND c.Changed = 1 THEN 1 ELSE 0 END) AS ChangedNotCrossed,
       CAST(MIN(CASE WHEN c.Changed = 1 THEN CASE WHEN c.Kpi LIKE '3%' THEN 100 * (c.Recorded - c.Adjusted) ELSE 100 * (c.Recorded - c.Adjusted) / NULLIF(ABS(c.Adjusted), 0) END END) AS decimal(12,3)) AS MinEffect,
       CAST(MAX(CASE WHEN c.Changed = 1 THEN CASE WHEN c.Kpi LIKE '3%' THEN 100 * (c.Recorded - c.Adjusted) ELSE 100 * (c.Recorded - c.Adjusted) / NULLIF(ABS(c.Adjusted), 0) END END) AS decimal(12,3)) AS MaxEffect,
       SUM(CASE WHEN c.Changed = 1 AND (c.Recorded IS NULL OR c.Adjusted IS NULL) THEN 1 ELSE 0 END) AS BlankOnOneSide
FROM @c c JOIN @x x ON x.Id = c.Id
GROUP BY c.Kpi, c.Scope ORDER BY c.Kpi, c.Scope;

PRINT '=== B2. Crossed or changed windows (KPI columns: 1 = changed)';
SELECT w.Family, w.Period, w.Side, w.Label, w.StartDate, w.EndDate, c.Scope, x.Crossed,
       MAX(CASE WHEN c.Kpi LIKE '1%' THEN CAST(c.Changed AS int) END) AS NS,
       MAX(CASE WHEN c.Kpi LIKE '2%' THEN CAST(c.Changed AS int) END) AS GP,
       MAX(CASE WHEN c.Kpi LIKE '3%' THEN CAST(c.Changed AS int) END) AS GM,
       MAX(CASE WHEN c.Kpi LIKE '4%' THEN CAST(c.Changed AS int) END) AS Ord,
       MAX(CASE WHEN c.Kpi LIKE '5%' THEN CAST(c.Changed AS int) END) AS Units,
       MAX(CASE WHEN c.Kpi LIKE '6%' THEN CAST(c.Changed AS int) END) AS Cust
FROM @w w JOIN @x x ON x.Id = w.Id JOIN @c c ON c.Id = w.Id
GROUP BY w.Family, w.Period, w.Side, w.Label, w.StartDate, w.EndDate, c.Scope, x.Crossed
HAVING x.Crossed = 1 OR MAX(CAST(c.Changed AS int)) = 1
ORDER BY w.Family, w.Period, w.Label, c.Scope;

PRINT '=== B3. Windows tested';
SELECT Family, Period, Side, COUNT(*) AS Windows, MIN(StartDate) AS EarliestStart, MAX(EndDate) AS LatestEnd
FROM @w GROUP BY Family, Period, Side ORDER BY Family, Period, Side;

PRINT '=== B4. Detail: recorded versus adjusted, changed cells only';
SELECT w.Family, w.Period, w.Side, w.Label, w.StartDate, w.EndDate, c.Scope, c.Kpi,
       CAST(c.Recorded AS decimal(19,6)) AS Recorded, CAST(c.Adjusted AS decimal(19,6)) AS Adjusted,
       CAST(c.Recorded - c.Adjusted AS decimal(19,6)) AS RecordedMinusAdjusted
FROM @c c JOIN @w w ON w.Id = c.Id
WHERE c.Changed = 1
ORDER BY w.Family, w.Period, w.Label, c.Scope, c.Kpi;
