/*
  80_expected_warnings.sql
  PURPOSE  Independent oracle for the comparability warnings. Derives, from the approved policy and the
           source evidence (literal values here, NOT the config tables), which warnings apply to every
           As Of Date x calendar type x period x channel selection x metric. A channel warning needs the
           channel in both the selection and the metric's inherent scope (Active Consumers: Internet only;
           Active Resellers: Reseller only).
  CONTEXT  Any database; reads no tables. Compared with the model by dax/validation/run_g4_warning_checks.ps1.
  OUTPUT   AsOf|Calendar|Period|Channels|Metric|Codes|HasWindow   (Codes in display order, empty if none)
           DW reseller Daily/WTD, DP displaced posting, COVR / COVI outside accepted coverage,
           COMP internet composition change, CONC reseller posting concentration.
*/
SET NOCOUNT ON;

WITH d AS (   -- Executive month-ends, plus dates that exercise coverage, leap-year and partial-month cases
    SELECT CAST(v AS date) AS AsOf FROM (VALUES
        ('20110331'), ('20110630'), ('20111231'), ('20120131'), ('20120229'), ('20130120'),
        ('20121231'), ('20130131'), ('20130228'), ('20130331'), ('20130430'), ('20130531'),
        ('20130630'), ('20130731'), ('20130831'), ('20130930'), ('20131031'), ('20131130')) x (v)
), w AS (
    SELECT d.AsOf, c.Calendar, p.Period,
           CASE p.Period
                WHEN 'Daily' THEN d.AsOf
                WHEN 'WTD'   THEN DATEADD(day, -(DATEDIFF(day, '19000101', d.AsOf) % 7), d.AsOf)
                WHEN 'MTD'   THEN DATEFROMPARTS(YEAR(d.AsOf), MONTH(d.AsOf), 1)
                WHEN 'QTD'   THEN DATEFROMPARTS(YEAR(d.AsOf), (MONTH(d.AsOf) - 1) / 3 * 3 + 1, 1)
                WHEN 'YTD'   THEN CASE c.Calendar WHEN 'Calendar' THEN DATEFROMPARTS(YEAR(d.AsOf), 1, 1)
                                  ELSE DATEFROMPARTS(YEAR(d.AsOf) - CASE WHEN MONTH(d.AsOf) < 7 THEN 1 ELSE 0 END, 7, 1) END
                WHEN 'R12M'  THEN CASE WHEN d.AsOf = EOMONTH(d.AsOf) THEN DATEADD(day, 1, EOMONTH(d.AsOf, -12)) END
           END AS CyStart
    FROM d
    CROSS JOIN (VALUES ('Fiscal'), ('Calendar')) c (Calendar)
    CROSS JOIN (VALUES ('Daily'), ('WTD'), ('MTD'), ('QTD'), ('YTD'), ('R12M')) p (Period)
), x AS (
    SELECT AsOf, Calendar, Period, CyStart,
           CASE WHEN CyStart IS NOT NULL THEN AsOf END AS CyEnd,
           CASE WHEN Period IN ('Daily', 'WTD') THEN DATEADD(day, -364, CyStart) ELSE DATEADD(year, -1, CyStart) END AS PyStart,
           CASE WHEN CyStart IS NULL THEN NULL
                WHEN Period IN ('Daily', 'WTD') THEN DATEADD(day, -364, AsOf)
                WHEN AsOf = EOMONTH(AsOf) THEN EOMONTH(AsOf, -12)
                ELSE DATEADD(year, -1, AsOf) END AS PyEnd
    FROM w
)
SELECT CONCAT(CONVERT(char(10), x.AsOf, 23), '|', x.Calendar, '|', x.Period, '|', ch.Channels, '|', m.Metric, '|',
       CASE WHEN x.CyStart IS NULL THEN '' ELSE CONCAT_WS(',',
           CASE WHEN s.Res = 1 AND x.Period IN ('Daily', 'WTD') THEN 'DW' END,
           CASE WHEN s.Res = 1 AND m.Displaced = 1 AND EXISTS (
                    SELECT 1 FROM (VALUES (CAST('20110301' AS date), CAST('20110228' AS date)), ('20110501', '20110430'),
                                          ('20110701', '20110630'), ('20110801', '20110731')) e (Recorded, Suspected)
                    WHERE CASE WHEN e.Recorded BETWEEN x.CyStart AND x.CyEnd THEN 1 ELSE 0 END <> CASE WHEN e.Suspected BETWEEN x.CyStart AND x.CyEnd THEN 1 ELSE 0 END
                       OR CASE WHEN e.Recorded BETWEEN x.PyStart AND x.PyEnd THEN 1 ELSE 0 END <> CASE WHEN e.Suspected BETWEEN x.PyStart AND x.PyEnd THEN 1 ELSE 0 END)
                THEN 'DP' END,
           CASE WHEN s.Res = 1 AND (x.CyStart < '20110101' OR x.PyStart < '20110101' OR x.CyEnd > '20131130' OR x.PyEnd > '20131130') THEN 'COVR' END,
           CASE WHEN s.Net = 1 AND (x.CyStart < '20110101' OR x.PyStart < '20110101' OR x.CyEnd > '20131231' OR x.PyEnd > '20131231') THEN 'COVI' END,
           CASE WHEN s.Net = 1 AND m.Composition = 1 AND x.CyEnd >= '20121228' AND x.PyEnd < '20121228' THEN 'COMP' END,
           CASE WHEN s.Res = 1 THEN 'CONC' END)
       END, '|', CASE WHEN x.CyStart IS NULL THEN 0 ELSE 1 END)
FROM x
CROSS JOIN (VALUES ('Unfiltered', 1, 1), ('Internet', 1, 0), ('Reseller', 0, 1), ('Both', 1, 1)) ch (Channels, Net, Res)
CROSS JOIN (VALUES ('Net Sales', 1, 0, 1, 1), ('Gross Profit', 1, 0, 1, 1), ('Gross Margin %', 1, 0, 1, 1), ('Orders', 1, 1, 1, 1), ('Units Sold', 1, 1, 1, 1),
                   ('Active Customers', 1, 1, 1, 1), ('Standard Product Cost', 1, 0, 1, 1), ('Active Resellers', 1, 0, 0, 1), ('Active Consumers', 0, 0, 1, 0)
           ) m (Metric, Displaced, Composition, OnInternet, OnReseller)
-- A channel is relevant only when it is selected and can contribute to the metric
CROSS APPLY (SELECT ch.Net * m.OnInternet AS Net, ch.Res * m.OnReseller AS Res) s
ORDER BY 1;
