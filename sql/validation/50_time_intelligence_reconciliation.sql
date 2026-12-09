/*
  50_time_intelligence_reconciliation.sql   (G3: TI-01, TI-02, TI-05..TI-10, CTX-01)
  Independent reconciliation of the Calc_Comparison results (CY, PY, Var, Var %) for the six primary KPIs.
  READ ONLY. Reads ONLY the original AdventureWorksDW2025 tables (FactInternetSales, FactResellerSales,
  DimSalesTerritory, DimProduct, DimProductSubcategory, DimProductCategory). Does NOT use the
  AdventureWorks_Reporting views, config tables or Dim_Date: every window boundary is computed here with
  its own date arithmetic. The only inputs shared with the model are the approved cutoff and the approved
  Executive Overview earliest selectable date (declared below).

  Window rules implemented independently (metrics.md section 5):
    Daily  CY = As Of Date;                     PY = CY - 364 days
    WTD    CY = Monday of the week .. As Of;    PY = CY - 364 days (both ends)
    MTD    CY = 1st of month .. As Of           QTD  CY = 1st of calendar quarter .. As Of
    YTD    CY = 1 July (Fiscal) or 1 January (Calendar) .. As Of
    R12M   CY = day after the month-end 12 months earlier .. As Of; month-end As Of only (partial: no window)
    MTD/QTD/YTD/R12M PY: start one year earlier; end = prior-year month-end when As Of is a month-end
    (2013-02-28 -> 2012-02-29), otherwise the same date one year earlier.
  Monday is computed from 1900-01-01 (a Monday), independent of @@DATEFIRST.

  Output (pipe-delimited, no header): Context|AsOf|CalendarType|Period|Channel|Item|Kpi|Value
    Item = CY, PY, Var, Var % for the KPIs; WINDOW for the four boundaries (Channel = *).
    Value is blank when there are no qualifying transactions (the model returns BLANK).
  Contexts and As Of Dates match dax/validation/11_time_intelligence_sweep.dax.
  Run: sqlcmd -S localhost -E -C -W -h -1 -s "|" -i 50_time_intelligence_reconciliation.sql
*/
SET NOCOUNT ON;
USE AdventureWorksDW2025;
GO
DECLARE @Cutoff   date = '20131130';  -- approved reporting cutoff (config.ReportingCutoff, active row)
DECLARE @Earliest date = '20121231';  -- Executive Overview earliest selectable date (approved profile)

WITH N AS (
    SELECT n FROM (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11),(12),(13),(14),(15),(16),(17),(18),(19),(20),(21),(22),(23)) AS v(n)
), CtxDate AS (
    SELECT CAST('ALL' AS varchar(20)) AS ctx, EOMONTH(@Earliest, n) AS asof FROM N WHERE EOMONTH(@Earliest, n) <= @Cutoff
    UNION ALL
    SELECT 'OVR', CAST(d AS date) FROM (VALUES ('20120229'), ('20130120'), ('20130303'), ('20131115')) AS v(d)
    UNION ALL
    SELECT c.ctx, CAST(d.d AS date)
    FROM (VALUES ('TERR_US'), ('CAT_BIKES'), ('CUST_RESELLER'), ('CAT_MULTI'), ('COMBO'), ('DATEFILTER')) AS c(ctx)
    CROSS JOIN (VALUES ('20130228'), ('20130630'), ('20131130')) AS d(d)
), W0 AS (
    SELECT cd.ctx, cd.asof, c.cal, p.period,
        CASE p.period
            WHEN 'Daily' THEN cd.asof
            WHEN 'WTD'   THEN DATEADD(DAY, -(DATEDIFF(DAY, CAST('19000101' AS date), cd.asof) % 7), cd.asof)
            WHEN 'MTD'   THEN DATEFROMPARTS(YEAR(cd.asof), MONTH(cd.asof), 1)
            WHEN 'QTD'   THEN DATEFROMPARTS(YEAR(cd.asof), ((MONTH(cd.asof) - 1) / 3) * 3 + 1, 1)
            WHEN 'YTD'   THEN CASE c.cal
                                  WHEN 'Fiscal' THEN DATEFROMPARTS(YEAR(cd.asof) - CASE WHEN MONTH(cd.asof) >= 7 THEN 0 ELSE 1 END, 7, 1)
                                  ELSE DATEFROMPARTS(YEAR(cd.asof), 1, 1) END
            WHEN 'R12M'  THEN CASE WHEN cd.asof = EOMONTH(cd.asof) THEN DATEADD(DAY, 1, EOMONTH(cd.asof, -12)) END
        END AS cy_start
    FROM CtxDate AS cd
    CROSS JOIN (VALUES ('Fiscal'), ('Calendar')) AS c(cal)
    CROSS JOIN (VALUES ('Daily'), ('WTD'), ('MTD'), ('QTD'), ('YTD'), ('R12M')) AS p(period)
), W AS (
    SELECT ctx, asof, cal, period, cy_start,
        CASE WHEN cy_start IS NOT NULL THEN asof END AS cy_end,
        CASE WHEN cy_start IS NULL THEN NULL
             WHEN period IN ('Daily', 'WTD') THEN DATEADD(DAY, -364, cy_start)
             ELSE DATEADD(YEAR, -1, cy_start) END AS py_start,
        CASE WHEN cy_start IS NULL THEN NULL
             WHEN period IN ('Daily', 'WTD') THEN DATEADD(DAY, -364, asof)
             WHEN asof = EOMONTH(asof) THEN EOMONTH(DATEADD(YEAR, -1, asof))
             ELSE DATEADD(YEAR, -1, asof) END AS py_end
    FROM W0
), WS AS (
    SELECT ctx, asof, cal, period, CAST('CY' AS varchar(2)) AS side, cy_start AS ws, cy_end AS we FROM W WHERE cy_start IS NOT NULL
    UNION ALL
    SELECT ctx, asof, cal, period, 'PY', py_start, py_end FROM W WHERE cy_start IS NOT NULL
), D AS (   -- day offsets 0..799 (covers the longest window, 366 days)
    SELECT a.n + 10 * b.n + 100 * c.n AS k
    FROM (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) AS a(n)
    CROSS JOIN (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) AS b(n)
    CROSS JOIN (VALUES (0),(1),(2),(3),(4),(5),(6),(7)) AS c(n)
), WD AS (  -- one row per window day, so lines join on an equality (window logic is unchanged)
    SELECT ws.ctx, ws.asof, ws.cal, ws.period, ws.side, DATEADD(DAY, D.k, ws.ws) AS d
    FROM WS AS ws
    JOIN D ON D.k <= DATEDIFF(DAY, ws.ws, ws.we)
), L AS (
    SELECT CAST(N'Internet' AS nvarchar(10)) AS ch, CAST(f.OrderDate AS date) AS od,
           CONCAT(N'I', f.SalesOrderNumber) AS ord, CONCAT(N'C', f.CustomerKey) AS ent, N'Consumer' AS ctype,
           f.SalesTerritoryKey AS tk, f.ProductKey AS pk, CAST(f.OrderQuantity AS int) AS q, f.SalesAmount AS sa, f.TotalProductCost AS tc
    FROM dbo.FactInternetSales AS f
    UNION ALL
    SELECT N'Reseller', CAST(f.OrderDate AS date), CONCAT(N'R', f.SalesOrderNumber), CONCAT(N'R', f.ResellerKey), N'Reseller',
           f.SalesTerritoryKey, f.ProductKey, CAST(f.OrderQuantity AS int), f.SalesAmount, f.TotalProductCost
    FROM dbo.FactResellerSales AS f
), X AS (
    SELECT L.*, t.SalesTerritoryCountry AS tcountry, t.SalesTerritoryGroup AS tgroup,
           COALESCE(pc.EnglishProductCategoryName, N'Not categorized') AS cat
    FROM L
    JOIN dbo.DimSalesTerritory AS t ON t.SalesTerritoryKey = L.tk
    LEFT JOIN dbo.DimProduct AS p ON p.ProductKey = L.pk
    LEFT JOIN dbo.DimProductSubcategory AS sc ON sc.ProductSubcategoryKey = p.ProductSubcategoryKey
    LEFT JOIN dbo.DimProductCategory AS pc ON pc.ProductCategoryKey = sc.ProductCategoryKey
), XC AS (  -- context membership of each line (the context filter definitions)
    SELECT c.ctx, X.*
    FROM X
    CROSS APPLY (VALUES
        (CAST('ALL' AS varchar(20)), 1),
        ('OVR', 1),
        ('DATEFILTER', 1),                                  -- the Dim_Date filter is replaced by the window
        ('TERR_US',       CASE WHEN X.tcountry = N'United States' THEN 1 ELSE 0 END),
        ('CAT_BIKES',     CASE WHEN X.cat = N'Bikes' THEN 1 ELSE 0 END),
        ('CUST_RESELLER', CASE WHEN X.ctype = N'Reseller' THEN 1 ELSE 0 END),
        ('CAT_MULTI',     CASE WHEN X.cat IN (N'Accessories', N'Clothing') THEN 1 ELSE 0 END),
        ('COMBO',         CASE WHEN X.tgroup = N'Europe' AND X.cat = N'Bikes' AND X.ctype = N'Consumer' THEN 1 ELSE 0 END)
    ) AS c(ctx, member)
    WHERE c.member = 1
), J AS (
    SELECT wd.ctx, wd.asof, wd.cal, wd.period, wd.side, xc.ch, xc.ord, xc.ent, xc.q, xc.sa, xc.tc
    FROM WD AS wd
    INNER HASH JOIN XC AS xc ON xc.ctx = wd.ctx AND xc.od = wd.d   -- hint: the VALUES-based CTEs are under-estimated
), A AS (   -- per channel, then all channels (distinct counts recomputed, never summed)
    SELECT ctx, asof, cal, period, side, ch AS channel,
           CAST(SUM(sa) AS float) AS ns, CAST(SUM(sa) - SUM(tc) AS float) AS gp, CAST(SUM(q) AS float) AS units,
           CAST(COUNT(DISTINCT ord) AS float) AS orders, CAST(COUNT(DISTINCT ent) AS float) AS cust
    FROM J GROUP BY ctx, asof, cal, period, side, ch
    UNION ALL
    SELECT ctx, asof, cal, period, side, N'All Channels',
           CAST(SUM(sa) AS float), CAST(SUM(sa) - SUM(tc) AS float), CAST(SUM(q) AS float),
           CAST(COUNT(DISTINCT ord) AS float), CAST(COUNT(DISTINCT ent) AS float)
    FROM J GROUP BY ctx, asof, cal, period, side
), G AS (   -- full grid: every window x channel scope, CY and PY side by side (missing side = no transactions)
    SELECT w.ctx, w.asof, w.cal, w.period, chs.channel,
           cy.ns AS cy_ns, cy.gp AS cy_gp, CASE WHEN cy.ns <> 0 THEN cy.gp / cy.ns END AS cy_gm, cy.orders AS cy_ord, cy.units AS cy_units, cy.cust AS cy_cust,
           py.ns AS py_ns, py.gp AS py_gp, CASE WHEN py.ns <> 0 THEN py.gp / py.ns END AS py_gm, py.orders AS py_ord, py.units AS py_units, py.cust AS py_cust
    FROM W AS w
    CROSS JOIN (VALUES (N'All Channels'), (N'Internet'), (N'Reseller')) AS chs(channel)
    LEFT JOIN A AS cy ON cy.ctx = w.ctx AND cy.asof = w.asof AND cy.cal = w.cal AND cy.period = w.period AND cy.side = 'CY' AND cy.channel = chs.channel
    LEFT JOIN A AS py ON py.ctx = w.ctx AND py.asof = w.asof AND py.cal = w.cal AND py.period = w.period AND py.side = 'PY' AND py.channel = chs.channel
), K AS (
    SELECT G.ctx, G.asof, G.cal, G.period, G.channel, k.kpi, k.cy, k.py, k.relative
    FROM G
    CROSS APPLY (VALUES
        ('Net Sales',        G.cy_ns,    G.py_ns,    1),
        ('Gross Profit',     G.cy_gp,    G.py_gp,    1),
        ('Gross Margin %',   G.cy_gm,    G.py_gm,    0),   -- Var in percentage points; Var % not applicable
        ('Orders',           G.cy_ord,   G.py_ord,   1),
        ('Units Sold',       G.cy_units, G.py_units, 1),
        ('Active Customers', G.cy_cust,  G.py_cust,  1)
    ) AS k(kpi, cy, py, relative)
), R AS (
    SELECT K.ctx, K.asof, K.cal, K.period, K.channel, i.item, K.kpi, i.v
    FROM K
    CROSS APPLY (VALUES
        ('CY', K.cy),
        ('PY', K.py),
        ('Var', CASE WHEN K.cy IS NOT NULL AND K.py IS NOT NULL THEN K.cy - K.py END),
        ('Var %', CASE WHEN K.relative = 1 AND K.cy IS NOT NULL AND K.py IS NOT NULL AND K.py > 0 THEN (K.cy - K.py) / K.py END)
    ) AS i(item, v)
)
SELECT CONCAT(ctx, '|', CONVERT(char(10), asof, 23), '|', cal, '|', period, '|', channel, '|', item, '|', kpi, '|',
              CASE WHEN v IS NULL THEN '' ELSE CONVERT(varchar(40), v, 3) END)
FROM R
UNION ALL
SELECT CONCAT(w.ctx, '|', CONVERT(char(10), w.asof, 23), '|', w.cal, '|', w.period, '|*|WINDOW|', b.kpi, '|', CONVERT(char(10), b.d, 23))
FROM W AS w
CROSS APPLY (VALUES ('CY Window Start', w.cy_start), ('CY Window End', w.cy_end), ('PY Window Start', w.py_start), ('PY Window End', w.py_end)) AS b(kpi, d);
GO
