/*
  Order & Fulfillment feasibility profiling (Step 30.1, 2026-12-13): follow-up queries.
  Findings: docs/data-discovery.md §14.
  Part 1: AdventureWorksDW2025, the five reseller orders with an 8-day ship interval.
  Part 2: AdventureWorks2025 (OLTP), a one-off aggregate SIGNAL CHECK for a possible Phase 2 candidate.
          It is not Phase 2 discovery: no grain, key, coverage or quality validation was performed.
          OLTP dates (2022-2025) do not align with the warehouse (2010-2014).
  READ-ONLY: SELECT statements only, three-part names. Nothing is written to any database.
  Run:  sqlcmd -S localhost -E -C -d AdventureWorksDW2025 -K ReadOnly -W -s "|" -i fulfillment_followup_and_phase2_signal.sql
*/
SET NOCOUNT ON;
PRINT '== DW: the 8-day reseller orders';
SELECT SalesOrderNumber, CONVERT(char(10),OrderDate,120) od, CONVERT(char(10),ShipDate,120) sd, CONVERT(char(10),DueDate,120) dd, COUNT(*) lines, SUM(SalesAmount) sales
FROM AdventureWorksDW2025.dbo.FactResellerSales WHERE DATEDIFF(day,OrderDate,ShipDate)=8
GROUP BY SalesOrderNumber, OrderDate, ShipDate, DueDate;
PRINT '== DW: other reseller orders on the same order dates';
SELECT CONVERT(char(10),OrderDate,120) od, DATEDIFF(day,OrderDate,ShipDate) o2s, COUNT(DISTINCT SalesOrderNumber) orders
FROM AdventureWorksDW2025.dbo.FactResellerSales
WHERE OrderDate IN (SELECT OrderDate FROM AdventureWorksDW2025.dbo.FactResellerSales WHERE DATEDIFF(day,OrderDate,ShipDate)=8)
GROUP BY OrderDate, DATEDIFF(day,OrderDate,ShipDate);
PRINT '== OLTP (Phase 2 signal only): header interval, status, ship method';
SELECT OnlineOrderFlag, Status, ShipMethodID, DATEDIFF(day,OrderDate,ShipDate) o2s, DATEDIFF(day,OrderDate,DueDate) o2d,
 COUNT(*) orders, MIN(CONVERT(char(10),OrderDate,120)) first_od, MAX(CONVERT(char(10),OrderDate,120)) last_od,
 MIN(Freight/NULLIF(SubTotal,0)) min_fr, MAX(Freight/NULLIF(SubTotal,0)) max_fr
FROM AdventureWorks2025.Sales.SalesOrderHeader
GROUP BY OnlineOrderFlag, Status, ShipMethodID, DATEDIFF(day,OrderDate,ShipDate), DATEDIFF(day,OrderDate,DueDate);
SELECT 'ShipMethod rows' t, COUNT(*) n FROM AdventureWorks2025.Purchasing.ShipMethod
UNION ALL SELECT 'PurchaseOrderHeader', COUNT(*) FROM AdventureWorks2025.Purchasing.PurchaseOrderHeader
UNION ALL SELECT 'WorkOrder', COUNT(*) FROM AdventureWorks2025.Production.WorkOrder
UNION ALL SELECT 'WorkOrder late (EndDate>DueDate)', COUNT(*) FROM AdventureWorks2025.Production.WorkOrder WHERE EndDate > DueDate;
PRINT '== OLTP purchasing: ship interval variability';
SELECT ShipMethodID, Status, COUNT(*) pos, MIN(DATEDIFF(day,OrderDate,ShipDate)) mn, MAX(DATEDIFF(day,OrderDate,ShipDate)) mx, COUNT(DISTINCT DATEDIFF(day,OrderDate,ShipDate)) n
FROM AdventureWorks2025.Purchasing.PurchaseOrderHeader GROUP BY ShipMethodID, Status;
PRINT '== OLTP work orders: completion vs due';
SELECT COUNT(*) wo, MIN(DATEDIFF(day,StartDate,EndDate)) mn_cycle, MAX(DATEDIFF(day,StartDate,EndDate)) mx_cycle, COUNT(DISTINCT DATEDIFF(day,StartDate,EndDate)) n_cycle,
 SUM(CASE WHEN EndDate>DueDate THEN 1 ELSE 0 END) late, MIN(DATEDIFF(day,DueDate,EndDate)) mn_late, MAX(DATEDIFF(day,DueDate,EndDate)) mx_late,
 MIN(CONVERT(char(10),StartDate,120)) first_start, MAX(CONVERT(char(10),EndDate,120)) last_end
FROM AdventureWorks2025.Production.WorkOrder;
