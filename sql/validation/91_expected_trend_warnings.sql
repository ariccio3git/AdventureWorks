/*
  91_expected_trend_warnings.sql   (G5A)
  PURPOSE  Independent oracle for the warnings on trend points. Derives, from the approved policy and source
           evidence (literal values here, NOT the config tables), which warnings apply to every
           As Of Date x calendar type x trend type x axis month x channel selection x metric.
           A point with a current-year value is tested on its CY and comparable PY windows. A point after the
           As Of Date (prior-year context only) is tested on the displayed prior-year window alone, so the
           composition warning (which needs a comparison) cannot apply.
           Daily/WTD warnings never apply to monthly points.
  CONTEXT  Any database; reads no tables. Compared by dax/validation/run_g5a_trend_warning_checks.ps1.
  OUTPUT   AsOf|Calendar|TrendType|YYYYMM|Channels|Metric|Codes|HasCY
           DP displaced posting, COVR / COVI outside accepted coverage, COMP internet composition change,
           CONC reseller posting concentration.
*/
SET NOCOUNT ON;

WITH d AS (   -- Executive month-ends, plus coverage, leap-year and partial-month cases
    SELECT CAST(v AS date) AS AsOf FROM (VALUES
        ('20110131'), ('20110630'), ('20111231'), ('20120229'), ('20130120'),
        ('20121231'), ('20130131'), ('20130228'), ('20130331'), ('20130430'), ('20130531'),
        ('20130630'), ('20130731'), ('20130831'), ('20130930'), ('20131031'), ('20131130')) x (v)
), p AS (
    SELECT d.AsOf, c.Calendar, t.TrendType, m.MStart,
           CASE WHEN t.TrendType = 'Cumulative YTD' THEN y.YStart ELSE m.MStart END AS BaseStart
    FROM d
    CROSS JOIN (VALUES ('Fiscal'), ('Calendar')) c (Calendar)
    CROSS JOIN (VALUES ('Monthly CY vs PY'), ('Trailing 12 Months'), ('Cumulative YTD')) t (TrendType)
    CROSS APPLY (SELECT CASE c.Calendar WHEN 'Calendar' THEN DATEFROMPARTS(YEAR(d.AsOf), 1, 1)
                        ELSE DATEFROMPARTS(YEAR(d.AsOf) - CASE WHEN MONTH(d.AsOf) < 7 THEN 1 ELSE 0 END, 7, 1) END AS YStart) y
    CROSS APPLY (SELECT DATEADD(month, n, CASE WHEN t.TrendType = 'Trailing 12 Months'
                                               THEN DATEADD(month, -11, DATEFROMPARTS(YEAR(d.AsOf), MONTH(d.AsOf), 1))
                                               ELSE y.YStart END) AS MStart
                 FROM (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11)) v (n)) m
), e AS (
    SELECT p.*, CASE WHEN p.MStart <= p.AsOf THEN 1 ELSE 0 END AS HasCy,
           CASE WHEN EOMONTH(p.MStart) <= p.AsOf THEN EOMONTH(p.MStart) ELSE p.AsOf END AS PointEnd
    FROM p
), x AS (
    SELECT e.AsOf, e.Calendar, e.TrendType, e.MStart, e.HasCy,
           CASE WHEN e.HasCy = 1 THEN e.BaseStart ELSE DATEADD(year, -1, e.BaseStart) END AS CyStart,
           CASE WHEN e.HasCy = 1 THEN e.PointEnd  ELSE EOMONTH(DATEADD(year, -1, e.MStart)) END AS CyEnd,
           DATEADD(year, -1, e.BaseStart) AS PyStart,
           CASE WHEN e.HasCy = 0 THEN EOMONTH(DATEADD(year, -1, e.MStart))
                WHEN e.PointEnd = EOMONTH(e.PointEnd) THEN EOMONTH(DATEADD(year, -1, e.PointEnd))
                ELSE DATEADD(year, -1, e.PointEnd) END AS PyEnd
    FROM e
)
SELECT CONCAT(CONVERT(char(10), x.AsOf, 23), '|', x.Calendar, '|', x.TrendType, '|', CONVERT(char(6), x.MStart, 112), '|', ch.Channels, '|', m.Metric, '|',
       CONCAT_WS(',',
           CASE WHEN s.Res = 1 AND m.Displaced = 1 AND EXISTS (
                    SELECT 1 FROM (VALUES (CAST('20110301' AS date), CAST('20110228' AS date)), ('20110501', '20110430'),
                                          ('20110701', '20110630'), ('20110801', '20110731')) v (Recorded, Suspected)
                    WHERE CASE WHEN v.Recorded BETWEEN x.CyStart AND x.CyEnd THEN 1 ELSE 0 END <> CASE WHEN v.Suspected BETWEEN x.CyStart AND x.CyEnd THEN 1 ELSE 0 END
                       OR CASE WHEN v.Recorded BETWEEN x.PyStart AND x.PyEnd THEN 1 ELSE 0 END <> CASE WHEN v.Suspected BETWEEN x.PyStart AND x.PyEnd THEN 1 ELSE 0 END)
                THEN 'DP' END,
           CASE WHEN s.Res = 1 AND (x.CyStart < '20110101' OR x.PyStart < '20110101' OR x.CyEnd > '20131130' OR x.PyEnd > '20131130') THEN 'COVR' END,
           CASE WHEN s.Net = 1 AND (x.CyStart < '20110101' OR x.PyStart < '20110101' OR x.CyEnd > '20131231' OR x.PyEnd > '20131231') THEN 'COVI' END,
           CASE WHEN s.Net = 1 AND m.Composition = 1 AND x.CyEnd >= '20121228' AND x.PyEnd < '20121228' THEN 'COMP' END,
           CASE WHEN s.Res = 1 THEN 'CONC' END), '|', x.HasCy)
FROM x
CROSS JOIN (VALUES ('Unfiltered', 1, 1), ('Internet', 1, 0), ('Reseller', 0, 1)) ch (Channels, Net, Res)
CROSS JOIN (VALUES ('Net Sales', 1, 0, 1, 1), ('Gross Profit', 1, 0, 1, 1), ('Gross Margin %', 1, 0, 1, 1), ('Orders', 1, 1, 1, 1), ('Units Sold', 1, 1, 1, 1),
                   ('Active Customers', 1, 1, 1, 1)
           ) m (Metric, Displaced, Composition, OnInternet, OnReseller)
CROSS APPLY (SELECT ch.Net * m.OnInternet AS Net, ch.Res * m.OnReseller AS Res) s
ORDER BY 1;
