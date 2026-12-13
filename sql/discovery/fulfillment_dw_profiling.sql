/*
  Order & Fulfillment feasibility profiling (Step 30.1, 2026-12-13): AdventureWorksDW2025 sales facts.
  Findings: docs/data-discovery.md §14.
  READ-ONLY: SELECT statements against the source warehouse. The only object created is the session-scoped
  temporary table #s in tempdb, which is dropped when the session ends. Nothing is written to any database.
  Run:  sqlcmd -S localhost -E -C -d AdventureWorksDW2025 -K ReadOnly -W -s "|" -i fulfillment_dw_profiling.sql
  The cutoff literal 2013-11-30 in P6 is the approved cutoff at the time of profiling (config.ReportingCutoff);
  it is a discovery parameter, not a reporting rule.
*/
SET NOCOUNT ON;
IF DB_NAME() <> N'AdventureWorksDW2025' THROW 50000, 'wrong db', 1;
WITH s AS (
 SELECT 'Internet' ch, SalesOrderNumber o, OrderDate od, DueDate dd, ShipDate sd, OrderDateKey odk, DueDateKey ddk, ShipDateKey sdk,
        SalesAmount a, Freight fr, TaxAmt tx, CarrierTrackingNumber ctn, CustomerPONumber po, SalesTerritoryKey t
 FROM dbo.FactInternetSales
 UNION ALL
 SELECT 'Reseller', SalesOrderNumber, OrderDate, DueDate, ShipDate, OrderDateKey, DueDateKey, ShipDateKey,
        SalesAmount, Freight, TaxAmt, CarrierTrackingNumber, CustomerPONumber, SalesTerritoryKey
 FROM dbo.FactResellerSales)
SELECT * INTO #s FROM s;

PRINT '== P1 line-level date integrity and intervals';
SELECT ch, COUNT(*) lines,
 SUM(CASE WHEN dd IS NULL THEN 1 ELSE 0 END) null_due, SUM(CASE WHEN sd IS NULL THEN 1 ELSE 0 END) null_ship,
 SUM(CASE WHEN ddk <> CONVERT(int,CONVERT(char(8),dd,112)) OR sdk <> CONVERT(int,CONVERT(char(8),sd,112)) THEN 1 ELSE 0 END) key_mismatch,
 SUM(CASE WHEN CAST(sd AS time)<>'00:00' OR CAST(dd AS time)<>'00:00' THEN 1 ELSE 0 END) has_time,
 MIN(DATEDIFF(day,od,sd)) min_o2s, MAX(DATEDIFF(day,od,sd)) max_o2s, COUNT(DISTINCT DATEDIFF(day,od,sd)) n_o2s,
 MIN(DATEDIFF(day,od,dd)) min_o2d, MAX(DATEDIFF(day,od,dd)) max_o2d, COUNT(DISTINCT DATEDIFF(day,od,dd)) n_o2d,
 SUM(CASE WHEN sd>dd THEN 1 ELSE 0 END) ship_after_due, SUM(CASE WHEN sd<od THEN 1 ELSE 0 END) ship_before_order,
 MIN(sd) first_ship, MAX(sd) last_ship, MIN(dd) first_due, MAX(dd) last_due
FROM #s GROUP BY ch;

PRINT '== P2 interval distribution (order->ship, order->due)';
SELECT ch, DATEDIFF(day,od,sd) o2s, DATEDIFF(day,od,dd) o2d, COUNT(*) lines, COUNT(DISTINCT o) orders
FROM #s GROUP BY ch, DATEDIFF(day,od,sd), DATEDIFF(day,od,dd) ORDER BY ch, o2s, o2d;

PRINT '== P3 within-order consistency (orders with >1 distinct value)';
SELECT ch, COUNT(*) orders,
 SUM(CASE WHEN n_od>1 THEN 1 ELSE 0 END) multi_order_date, SUM(CASE WHEN n_sd>1 THEN 1 ELSE 0 END) multi_ship_date,
 SUM(CASE WHEN n_dd>1 THEN 1 ELSE 0 END) multi_due_date, SUM(CASE WHEN n_t>1 THEN 1 ELSE 0 END) multi_territory,
 SUM(CASE WHEN n_ctn>1 THEN 1 ELSE 0 END) multi_tracking, SUM(CASE WHEN n_po>1 THEN 1 ELSE 0 END) multi_po
FROM (SELECT ch,o,COUNT(DISTINCT od) n_od,COUNT(DISTINCT sd) n_sd,COUNT(DISTINCT dd) n_dd,COUNT(DISTINCT t) n_t,
             COUNT(DISTINCT ctn) n_ctn, COUNT(DISTINCT po) n_po FROM #s GROUP BY ch,o) x GROUP BY ch;

PRINT '== P4 shipping attributes';
SELECT ch, SUM(CASE WHEN ctn IS NULL THEN 1 ELSE 0 END) null_tracking, COUNT(DISTINCT ctn) distinct_tracking,
 SUM(CASE WHEN po IS NULL THEN 1 ELSE 0 END) null_po, COUNT(DISTINCT po) distinct_po, COUNT(DISTINCT o) orders
FROM #s GROUP BY ch;
SELECT 'tracking shared across orders' chk, COUNT(*) n FROM (SELECT ctn FROM #s WHERE ctn IS NOT NULL GROUP BY ctn HAVING COUNT(DISTINCT o)>1) x;
SELECT TOP 3 ch, ctn, po FROM #s WHERE ctn IS NOT NULL ORDER BY o;

PRINT '== P5 freight and tax as share of SalesAmount';
SELECT ch, SUM(fr) freight, SUM(a) sales, SUM(fr)/SUM(a) freight_pct, SUM(tx)/SUM(a) tax_pct,
 SUM(CASE WHEN ABS(fr - a*0.025) > 0.01 THEN 1 ELSE 0 END) lines_freight_not_2_5pct,
 SUM(CASE WHEN ABS(tx - a*0.08) > 0.01 THEN 1 ELSE 0 END) lines_tax_not_8pct,
 MIN(CASE WHEN a<>0 THEN fr/a END) min_ratio, MAX(CASE WHEN a<>0 THEN fr/a END) max_ratio,
 SUM(CASE WHEN fr=0 THEN 1 ELSE 0 END) zero_freight
FROM #s GROUP BY ch;

PRINT '== P6 cutoff leakage: orders on/before 2013-11-30 shipped/due after it';
SELECT ch, COUNT(DISTINCT o) orders_le_cutoff,
 COUNT(DISTINCT CASE WHEN sd > '2013-11-30' THEN o END) shipped_after_cutoff,
 COUNT(DISTINCT CASE WHEN dd > '2013-11-30' THEN o END) due_after_cutoff,
 SUM(CASE WHEN sd > '2013-11-30' THEN a ELSE 0 END) sales_shipped_after
FROM #s WHERE od <= '2013-11-30' GROUP BY ch;

PRINT '== P7 interval stability by year and territory (distinct o2s values)';
SELECT ch, YEAR(od) yr, COUNT(DISTINCT DATEDIFF(day,od,sd)) n_o2s, MIN(DATEDIFF(day,od,sd)) mn, MAX(DATEDIFF(day,od,sd)) mx,
 COUNT(DISTINCT t) territories FROM #s GROUP BY ch, YEAR(od) ORDER BY ch, yr;

PRINT '== P8 ship weekday mix by channel (follows order weekday, one week later)';
SELECT ch, DATENAME(weekday, sd) wd, COUNT(DISTINCT o) orders FROM #s GROUP BY ch, DATENAME(weekday, sd), DATEPART(weekday,sd) ORDER BY ch, DATEPART(weekday,sd);

PRINT '== P9 freight per order and average order value by channel';
SELECT ch, COUNT(DISTINCT o) orders, SUM(fr)/COUNT(DISTINCT o) freight_per_order, SUM(a)/COUNT(DISTINCT o) aov FROM #s GROUP BY ch;
