/*
  90_trend_reconciliation.sql   (G5A: TRD-01, TRD-02)
  Independent reconciliation of the trend items of Calc_Comparison (Trend CY, Trend PY, Trend PY Comparable,
  Trend Var, Trend Var %) for the six primary KPIs.
  READ ONLY on the source. Reads ONLY the original AdventureWorksDW2025 tables; uses session temp tables.
  Does NOT use the AdventureWorks_Reporting views, config tables or Dim_Date: every month and window
  boundary is computed here.

  Rules implemented independently (metrics.md sections 5 and 6):
    Axis    Monthly / Cumulative: the 12 months of the fiscal (July) or calendar year containing the As Of Date.
            Trailing: the 12 months ending with the As Of Date's month.
    CY      Monthly / Trailing: month start .. min(month-end, As Of). Cumulative: year start .. the same end.
            No CY for months starting after the As Of Date.
    PY comparable   CY start one year earlier .. prior-year month-end when CY ends on a month-end,
                    otherwise the same date one year earlier. Variance base.
    PY shown        Monthly / Cumulative: full context, CY start one year earlier .. end of the same month a
                    year earlier (every axis month). Trailing: the comparable PY.

  Output (pipe-delimited): Context|AsOf|CalendarType|TrendType|YYYYMM|Channel|Item|Kpi|Value
    Value is blank when there are no qualifying transactions.
  Contexts and As Of Dates match dax/validation/14_trend_sweep.dax.
  Run: sqlcmd -S localhost -E -C -W -h -1 -s "|" -i 90_trend_reconciliation.sql
*/
SET NOCOUNT ON;
USE AdventureWorksDW2025;
GO
-- Contexts and As Of Dates
CREATE TABLE #CtxDate (ctx varchar(20) NOT NULL, asof date NOT NULL);
INSERT INTO #CtxDate (ctx, asof)
SELECT 'ALL', EOMONTH('20121231', n) FROM (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11)) AS v(n);   -- 12 Executive month-ends
INSERT INTO #CtxDate VALUES
    ('HIST', '20110131'), ('HIST', '20110630'), ('HIST', '20110731'), ('HIST', '20111231'), ('HIST', '20120229'),  -- historical and leap-year boundaries
    ('PART', '20120215'), ('PART', '20130120'), ('PART', '20131115');                                             -- partial months (daily override)
INSERT INTO #CtxDate
SELECT c.ctx, d.d
FROM (VALUES ('TERR_US'), ('CAT_BIKES'), ('CUST_RESELLER'), ('CAT_MULTI'), ('COMBO')) AS c(ctx)
CROSS JOIN (VALUES (CAST('20130228' AS date)), ('20131130')) AS d(d);

-- Windows: one row per context x As Of x calendar x trend type x axis month
SELECT cd.ctx, cd.asof, c.cal, t.ttype, m.mstart,
       x.cy_start, x.cy_end,
       DATEADD(YEAR, -1, x.cy_start) AS pyc_start,
       CASE WHEN x.cy_end IS NULL THEN NULL
            WHEN x.cy_end = EOMONTH(x.cy_end) THEN EOMONTH(DATEADD(YEAR, -1, x.cy_end))
            ELSE DATEADD(YEAR, -1, x.cy_end) END AS pyc_end,
       DATEADD(YEAR, -1, x.base_start) AS pyf_start,
       EOMONTH(DATEADD(YEAR, -1, m.mstart)) AS pyf_end
INTO #W
FROM #CtxDate AS cd
CROSS JOIN (VALUES ('Fiscal'), ('Calendar')) AS c(cal)
CROSS JOIN (VALUES ('Monthly CY vs PY'), ('Trailing 12 Months'), ('Cumulative YTD')) AS t(ttype)
CROSS APPLY (SELECT CASE c.cal
                        WHEN 'Fiscal' THEN DATEFROMPARTS(YEAR(cd.asof) - CASE WHEN MONTH(cd.asof) >= 7 THEN 0 ELSE 1 END, 7, 1)
                        ELSE DATEFROMPARTS(YEAR(cd.asof), 1, 1) END AS ystart) AS y
CROSS APPLY (SELECT DATEADD(MONTH, n,
                        CASE WHEN t.ttype = 'Trailing 12 Months'
                             THEN DATEADD(MONTH, -11, DATEFROMPARTS(YEAR(cd.asof), MONTH(cd.asof), 1))
                             ELSE y.ystart END) AS mstart
             FROM (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11)) AS v(n)) AS m
CROSS APPLY (SELECT CASE WHEN t.ttype = 'Cumulative YTD' THEN y.ystart ELSE m.mstart END AS base_start) AS b
CROSS APPLY (SELECT b.base_start,
                    CASE WHEN m.mstart <= cd.asof THEN b.base_start END AS cy_start,
                    CASE WHEN m.mstart <= cd.asof THEN CASE WHEN EOMONTH(m.mstart) <= cd.asof THEN EOMONTH(m.mstart) ELSE cd.asof END END AS cy_end) AS x;

-- Source lines with context membership
SELECT CAST(N'Internet' AS nvarchar(10)) AS ch, CAST(f.OrderDate AS date) AS od,
       CONCAT(N'I', f.SalesOrderNumber) AS ord, CONCAT(N'C', f.CustomerKey) AS ent, CAST(N'Consumer' AS nvarchar(10)) AS ctype,
       f.SalesTerritoryKey AS tk, f.ProductKey AS pk, CAST(f.OrderQuantity AS int) AS q, f.SalesAmount AS sa, f.TotalProductCost AS tc
INTO #L
FROM dbo.FactInternetSales AS f;
INSERT INTO #L
SELECT N'Reseller', CAST(f.OrderDate AS date), CONCAT(N'R', f.SalesOrderNumber), CONCAT(N'R', f.ResellerKey), N'Reseller',
       f.SalesTerritoryKey, f.ProductKey, CAST(f.OrderQuantity AS int), f.SalesAmount, f.TotalProductCost
FROM dbo.FactResellerSales AS f;

SELECT c.fctx, L.ch, L.od, L.ord, L.ent, L.q, L.sa, L.tc
INTO #X
FROM #L AS L
JOIN dbo.DimSalesTerritory AS t ON t.SalesTerritoryKey = L.tk
LEFT JOIN dbo.DimProduct AS p ON p.ProductKey = L.pk
LEFT JOIN dbo.DimProductSubcategory AS sc ON sc.ProductSubcategoryKey = p.ProductSubcategoryKey
LEFT JOIN dbo.DimProductCategory AS pc ON pc.ProductCategoryKey = sc.ProductCategoryKey
CROSS APPLY (SELECT COALESCE(pc.EnglishProductCategoryName, N'Not categorized') AS cat) AS k
CROSS APPLY (VALUES
    (CAST('NONE' AS varchar(20)), 1),
    ('TERR_US',       CASE WHEN t.SalesTerritoryCountry = N'United States' THEN 1 ELSE 0 END),
    ('CAT_BIKES',     CASE WHEN k.cat = N'Bikes' THEN 1 ELSE 0 END),
    ('CUST_RESELLER', CASE WHEN L.ctype = N'Reseller' THEN 1 ELSE 0 END),
    ('CAT_MULTI',     CASE WHEN k.cat IN (N'Accessories', N'Clothing') THEN 1 ELSE 0 END),
    ('COMBO',         CASE WHEN t.SalesTerritoryGroup = N'Europe' AND k.cat = N'Bikes' AND L.ctype = N'Consumer' THEN 1 ELSE 0 END)
) AS c(fctx, member)
WHERE c.member = 1;
CREATE CLUSTERED INDEX ix ON #X (fctx, od);

-- Distinct windows, each aggregated once (distinct counts recomputed over the whole range, never summed)
SELECT DISTINCT CASE WHEN w.ctx IN ('ALL', 'HIST', 'PART') THEN 'NONE' ELSE w.ctx END AS fctx, v.ws, v.we
INTO #U
FROM #W AS w
CROSS APPLY (VALUES (w.cy_start, w.cy_end), (w.pyc_start, w.pyc_end), (w.pyf_start, w.pyf_end)) AS v(ws, we)
WHERE v.ws IS NOT NULL AND v.we IS NOT NULL;

SELECT u.fctx, u.ws, u.we, ISNULL(CAST(x.ch AS nvarchar(12)), N'All Channels') AS channel,
       CAST(SUM(x.sa) AS float) AS ns, CAST(SUM(x.sa) - SUM(x.tc) AS float) AS gp, CAST(SUM(x.q) AS float) AS units,
       CAST(COUNT(DISTINCT x.ord) AS float) AS orders, CAST(COUNT(DISTINCT x.ent) AS float) AS cust
INTO #A
FROM #U AS u
JOIN #X AS x ON x.fctx = u.fctx AND x.od >= u.ws AND x.od <= u.we
GROUP BY GROUPING SETS ((u.fctx, u.ws, u.we, x.ch), (u.fctx, u.ws, u.we));

;WITH G AS (
    SELECT w.ctx, w.asof, w.cal, w.ttype, w.mstart, chs.channel, k.kpi, k.relative,
           k.cy, k.pyc, CASE WHEN w.ttype = 'Trailing 12 Months' THEN k.pyc ELSE k.pyf END AS pyshown
    FROM #W AS w
    CROSS APPLY (SELECT CASE WHEN w.ctx IN ('ALL', 'HIST', 'PART') THEN 'NONE' ELSE w.ctx END AS fctx) AS f
    CROSS JOIN (VALUES (N'All Channels'), (N'Internet'), (N'Reseller')) AS chs(channel)
    LEFT JOIN #A AS c ON c.fctx = f.fctx AND c.ws = w.cy_start  AND c.we = w.cy_end  AND c.channel = chs.channel
    LEFT JOIN #A AS p ON p.fctx = f.fctx AND p.ws = w.pyc_start AND p.we = w.pyc_end AND p.channel = chs.channel
    LEFT JOIN #A AS q ON q.fctx = f.fctx AND q.ws = w.pyf_start AND q.we = w.pyf_end AND q.channel = chs.channel
    CROSS APPLY (VALUES
        ('Net Sales',        c.ns,     p.ns,     q.ns,     1),
        ('Gross Profit',     c.gp,     p.gp,     q.gp,     1),
        ('Gross Margin %',   CASE WHEN c.ns <> 0 THEN c.gp / c.ns END, CASE WHEN p.ns <> 0 THEN p.gp / p.ns END, CASE WHEN q.ns <> 0 THEN q.gp / q.ns END, 0),
        ('Orders',           c.orders, p.orders, q.orders, 1),
        ('Units Sold',       c.units,  p.units,  q.units,  1),
        ('Active Customers', c.cust,   p.cust,   q.cust,   1)
    ) AS k(kpi, cy, pyc, pyf, relative)
)
SELECT CONCAT(G.ctx, '|', CONVERT(char(10), G.asof, 23), '|', G.cal, '|', G.ttype, '|', CONVERT(char(6), G.mstart, 112), '|', G.channel, '|', i.item, '|', G.kpi, '|',
              CASE WHEN i.v IS NULL THEN '' ELSE CONVERT(varchar(40), i.v, 3) END)
FROM G
CROSS APPLY (VALUES
    ('Trend CY', G.cy),
    ('Trend PY', G.pyshown),
    ('Trend PY Comparable', G.pyc),
    ('Trend Var', CASE WHEN G.cy IS NOT NULL AND G.pyc IS NOT NULL THEN G.cy - G.pyc END),
    ('Trend Var %', CASE WHEN G.relative = 1 AND G.cy IS NOT NULL AND G.pyc IS NOT NULL AND G.pyc > 0 THEN (G.cy - G.pyc) / G.pyc END)
) AS i(item, v);

DROP TABLE #CtxDate, #W, #L, #X, #U, #A;
GO
