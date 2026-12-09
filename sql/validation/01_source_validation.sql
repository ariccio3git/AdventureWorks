/*
  01_source_validation.sql
  PURPOSE  Source-side validation that needs no reporting database: order-number format,
           grain, key designs (Order Key, Customer Key), customer identity, referential
           integrity, NA territory, date dimension, and source baselines for later reconciliation.
  CONTEXT  Any database; read-only SELECTs using three-part names into AdventureWorksDW2025.
  RUN      sqlcmd -S localhost -E -C -b -W -i sql/validation/01_source_validation.sql
  RESULT   PASS / FAIL where an expected value exists; INFO rows are baselines to reconcile against later.
*/
SET NOCOUNT ON;

SELECT TestId, [Check], Expected, Actual,
       CASE WHEN Expected IS NULL THEN 'INFO' WHEN Actual = Expected THEN 'PASS' ELSE 'FAIL' END AS Result
FROM (
    -- KEY-01 order-number format: 'SO' + exactly five digits, no NULLs
    SELECT 'KEY-01a' AS TestId, 'Internet order numbers not matching SO+5 digits (incl. NULL)' AS [Check], '0' AS Expected,
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.FactInternetSales WHERE SalesOrderNumber IS NULL OR SalesOrderNumber NOT LIKE 'SO[0-9][0-9][0-9][0-9][0-9]')) AS Actual
    UNION ALL SELECT 'KEY-01b', 'Reseller order numbers not matching SO+5 digits (incl. NULL)', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.FactResellerSales WHERE SalesOrderNumber IS NULL OR SalesOrderNumber NOT LIKE 'SO[0-9][0-9][0-9][0-9][0-9]'))

    -- Grain: channel + order number + line number
    UNION ALL SELECT 'PRE-GRAIN-01', 'Internet duplicate (order, line) pairs, incl. NULL line numbers', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM (SELECT SalesOrderNumber, SalesOrderLineNumber FROM AdventureWorksDW2025.dbo.FactInternetSales GROUP BY SalesOrderNumber, SalesOrderLineNumber HAVING COUNT(*) > 1) d) + (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.FactInternetSales WHERE SalesOrderLineNumber IS NULL))
    UNION ALL SELECT 'PRE-GRAIN-02', 'Reseller duplicate (order, line) pairs, incl. NULL line numbers', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM (SELECT SalesOrderNumber, SalesOrderLineNumber FROM AdventureWorksDW2025.dbo.FactResellerSales GROUP BY SalesOrderNumber, SalesOrderLineNumber HAVING COUNT(*) > 1) d) + (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.FactResellerSales WHERE SalesOrderLineNumber IS NULL))
    UNION ALL SELECT 'PRE-GRAIN-03', 'Order numbers present in both channels', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM (SELECT SalesOrderNumber FROM AdventureWorksDW2025.dbo.FactInternetSales INTERSECT SELECT SalesOrderNumber FROM AdventureWorksDW2025.dbo.FactResellerSales) x))

    -- Order Key design: Internet = n*2, Reseller = n*2+1. One-to-one with channel-qualified order; one key per order across its lines.
    UNION ALL SELECT 'PRE-KEY-02a', 'Distinct channel-qualified orders', '31455',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM (SELECT 1 AS ch, SalesOrderNumber FROM AdventureWorksDW2025.dbo.FactInternetSales GROUP BY SalesOrderNumber UNION ALL SELECT 2, SalesOrderNumber FROM AdventureWorksDW2025.dbo.FactResellerSales GROUP BY SalesOrderNumber) o))
    UNION ALL SELECT 'PRE-KEY-02b', 'Distinct generated Order Keys (must equal distinct orders)', '31455',
           CONVERT(varchar(40), (SELECT COUNT_BIG(DISTINCT k) FROM (SELECT CAST(SUBSTRING(SalesOrderNumber, 3, 5) AS int) * 2 AS k FROM AdventureWorksDW2025.dbo.FactInternetSales UNION ALL SELECT CAST(SUBSTRING(SalesOrderNumber, 3, 5) AS int) * 2 + 1 FROM AdventureWorksDW2025.dbo.FactResellerSales) x))
    UNION ALL SELECT 'PRE-KEY-02c', 'Order Keys mapping to more than one qualified order', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM (SELECT k FROM (SELECT CAST(SUBSTRING(SalesOrderNumber, 3, 5) AS int) * 2 AS k, SalesOrderNumber FROM AdventureWorksDW2025.dbo.FactInternetSales UNION ALL SELECT CAST(SUBSTRING(SalesOrderNumber, 3, 5) AS int) * 2 + 1, SalesOrderNumber FROM AdventureWorksDW2025.dbo.FactResellerSales) x GROUP BY k HAVING COUNT(DISTINCT SalesOrderNumber) > 1) y))
    UNION ALL SELECT 'PRE-KEY-02d', 'Qualified orders with more than one Order Key (lines disagree)', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM (SELECT SalesOrderNumber FROM (SELECT SalesOrderNumber, CAST(SUBSTRING(SalesOrderNumber, 3, 5) AS int) * 2 AS k FROM AdventureWorksDW2025.dbo.FactInternetSales UNION ALL SELECT SalesOrderNumber, CAST(SUBSTRING(SalesOrderNumber, 3, 5) AS int) * 2 + 1 FROM AdventureWorksDW2025.dbo.FactResellerSales) x GROUP BY SalesOrderNumber HAVING COUNT(DISTINCT k) > 1) y))
    UNION ALL SELECT 'PRE-KEY-02e', 'Maximum Order Key (int range 2,147,483,647)', NULL,
           CONVERT(varchar(40), (SELECT MAX(CAST(SUBSTRING(SalesOrderNumber, 3, 5) AS bigint)) * 2 + 1 FROM (SELECT SalesOrderNumber FROM AdventureWorksDW2025.dbo.FactInternetSales UNION ALL SELECT SalesOrderNumber FROM AdventureWorksDW2025.dbo.FactResellerSales) x))

    -- Customer identity: surrogate key vs business key
    UNION ALL SELECT 'PRE-ID-01', 'DimCustomer NULL or duplicate CustomerAlternateKey', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.DimCustomer WHERE CustomerAlternateKey IS NULL) + (SELECT COUNT_BIG(*) FROM (SELECT CustomerAlternateKey FROM AdventureWorksDW2025.dbo.DimCustomer GROUP BY CustomerAlternateKey HAVING COUNT(*) > 1) d))
    UNION ALL SELECT 'PRE-ID-02', 'DimReseller NULL or duplicate ResellerAlternateKey', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.DimReseller WHERE ResellerAlternateKey IS NULL) + (SELECT COUNT_BIG(*) FROM (SELECT ResellerAlternateKey FROM AdventureWorksDW2025.dbo.DimReseller GROUP BY ResellerAlternateKey HAVING COUNT(*) > 1) d))
    UNION ALL SELECT 'PRE-ID-03', 'Business keys with more than one surrogate key (customers + resellers)', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM (SELECT CustomerAlternateKey FROM AdventureWorksDW2025.dbo.DimCustomer GROUP BY CustomerAlternateKey HAVING COUNT(DISTINCT CustomerKey) > 1) a) + (SELECT COUNT_BIG(*) FROM (SELECT ResellerAlternateKey FROM AdventureWorksDW2025.dbo.DimReseller GROUP BY ResellerAlternateKey HAVING COUNT(DISTINCT ResellerKey) > 1) b))

    -- Customer Key design: Consumer = CustomerKey*2 (even), Reseller = ResellerKey*2+1 (odd)
    UNION ALL SELECT 'PRE-KEY-03a', 'Customer + reseller rows', '19185',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.DimCustomer) + (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.DimReseller))
    UNION ALL SELECT 'PRE-KEY-03b', 'Distinct generated Customer Keys (collisions = rows - distinct)', '19185',
           CONVERT(varchar(40), (SELECT COUNT_BIG(DISTINCT k) FROM (SELECT CAST(CustomerKey AS bigint) * 2 AS k FROM AdventureWorksDW2025.dbo.DimCustomer UNION ALL SELECT CAST(ResellerKey AS bigint) * 2 + 1 FROM AdventureWorksDW2025.dbo.DimReseller) x))
    UNION ALL SELECT 'PRE-KEY-03c', 'Generated Customer Keys with wrong parity (consumer odd / reseller even)', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.DimCustomer WHERE (CAST(CustomerKey AS bigint) * 2) % 2 <> 0) + (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.DimReseller WHERE (CAST(ResellerKey AS bigint) * 2 + 1) % 2 <> 1))
    UNION ALL SELECT 'PRE-KEY-03d', 'Entities with recorded sales: consumers (sold in Internet) + resellers (sold in Reseller)', '19119',
           CONVERT(varchar(40), (SELECT COUNT_BIG(DISTINCT CustomerKey) FROM AdventureWorksDW2025.dbo.FactInternetSales) + (SELECT COUNT_BIG(DISTINCT ResellerKey) FROM AdventureWorksDW2025.dbo.FactResellerSales))

    -- Referential integrity of fact keys
    UNION ALL SELECT 'PRE-RI-01', 'Fact rows with NULL or unmatched CustomerKey / ResellerKey', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.FactInternetSales f WHERE NOT EXISTS (SELECT 1 FROM AdventureWorksDW2025.dbo.DimCustomer c WHERE c.CustomerKey = f.CustomerKey)) + (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.FactResellerSales f WHERE NOT EXISTS (SELECT 1 FROM AdventureWorksDW2025.dbo.DimReseller r WHERE r.ResellerKey = f.ResellerKey)))
    UNION ALL SELECT 'PRE-RI-02', 'Fact rows with NULL or unmatched ProductKey', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.FactInternetSales f WHERE NOT EXISTS (SELECT 1 FROM AdventureWorksDW2025.dbo.DimProduct p WHERE p.ProductKey = f.ProductKey)) + (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.FactResellerSales f WHERE NOT EXISTS (SELECT 1 FROM AdventureWorksDW2025.dbo.DimProduct p WHERE p.ProductKey = f.ProductKey)))
    UNION ALL SELECT 'PRE-RI-03', 'Fact rows whose territory is missing from DimSalesTerritory excluding key 11', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.FactInternetSales f WHERE NOT EXISTS (SELECT 1 FROM AdventureWorksDW2025.dbo.DimSalesTerritory t WHERE t.SalesTerritoryKey = f.SalesTerritoryKey AND t.SalesTerritoryKey <> 11)) + (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.FactResellerSales f WHERE NOT EXISTS (SELECT 1 FROM AdventureWorksDW2025.dbo.DimSalesTerritory t WHERE t.SalesTerritoryKey = f.SalesTerritoryKey AND t.SalesTerritoryKey <> 11)))
    UNION ALL SELECT 'PRE-RI-04', 'Fact rows referencing excluded territory key 11 (NA)', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.FactInternetSales WHERE SalesTerritoryKey = 11) + (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.FactResellerSales WHERE SalesTerritoryKey = 11))
    UNION ALL SELECT 'PRE-RI-05', 'Fact rows whose OrderDate is missing from DimDate', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.FactInternetSales f WHERE NOT EXISTS (SELECT 1 FROM AdventureWorksDW2025.dbo.DimDate d WHERE d.FullDateAlternateKey = CAST(f.OrderDate AS date))) + (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.FactResellerSales f WHERE NOT EXISTS (SELECT 1 FROM AdventureWorksDW2025.dbo.DimDate d WHERE d.FullDateAlternateKey = CAST(f.OrderDate AS date))))
    UNION ALL SELECT 'PRE-RI-06', 'Fact rows where OrderDate disagrees with OrderDateKey or carries a time part', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.FactInternetSales WHERE CONVERT(int, CONVERT(char(8), OrderDate, 112)) <> OrderDateKey OR OrderDate <> CAST(OrderDate AS date)) + (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.FactResellerSales WHERE CONVERT(int, CONVERT(char(8), OrderDate, 112)) <> OrderDateKey OR OrderDate <> CAST(OrderDate AS date)))

    -- Date dimension
    UNION ALL SELECT 'PRE-DATE-01a', 'DimDate rows', '3652', CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.DimDate))
    UNION ALL SELECT 'PRE-DATE-01b', 'DimDate range', '2005-01-01 to 2014-12-31', (SELECT CONVERT(varchar(10), MIN(FullDateAlternateKey)) + ' to ' + CONVERT(varchar(10), MAX(FullDateAlternateKey)) FROM AdventureWorksDW2025.dbo.DimDate)
    UNION ALL SELECT 'PRE-DATE-01c', 'DimDate duplicate dates plus gaps (days in range minus rows)', '0',
           CONVERT(varchar(40), (SELECT (COUNT_BIG(*) - COUNT_BIG(DISTINCT FullDateAlternateKey)) + (DATEDIFF(DAY, MIN(FullDateAlternateKey), MAX(FullDateAlternateKey)) + 1 - COUNT_BIG(DISTINCT FullDateAlternateKey)) FROM AdventureWorksDW2025.dbo.DimDate))
    UNION ALL SELECT 'PRE-DATE-01d', 'DimDate rows where DateKey is not yyyymmdd of the date', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.DimDate WHERE DateKey <> CONVERT(int, CONVERT(char(8), FullDateAlternateKey, 112))))

    -- Dimension counts
    UNION ALL SELECT 'PRE-DIM-01', 'DimProduct rows', '606', CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.DimProduct))
    UNION ALL SELECT 'PRE-DIM-02', 'DimSalesTerritory rows (11 in source; 10 after excluding key 11)', '11', CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.DimSalesTerritory))
    UNION ALL SELECT 'PRE-DIM-03', 'Products with sales but no subcategory (information)', NULL,
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.DimProduct p WHERE p.ProductSubcategoryKey IS NULL AND (EXISTS (SELECT 1 FROM AdventureWorksDW2025.dbo.FactInternetSales f WHERE f.ProductKey = p.ProductKey) OR EXISTS (SELECT 1 FROM AdventureWorksDW2025.dbo.FactResellerSales f WHERE f.ProductKey = p.ProductKey))))

    -- Source baselines for reconciliation (SRC-01, SRC-02): independent of the reporting views
    UNION ALL SELECT 'BASE-SRC-01a', 'Internet rows', '60398', CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.FactInternetSales))
    UNION ALL SELECT 'BASE-SRC-01b', 'Reseller rows', '60855', CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.FactResellerSales))
    UNION ALL SELECT 'BASE-SRC-02a', 'Internet SUM(OrderQuantity)', NULL, CONVERT(varchar(40), (SELECT SUM(CAST(OrderQuantity AS bigint)) FROM AdventureWorksDW2025.dbo.FactInternetSales))
    UNION ALL SELECT 'BASE-SRC-02b', 'Internet SUM(SalesAmount)', NULL, CONVERT(varchar(40), (SELECT SUM(CAST(SalesAmount AS decimal(19,4))) FROM AdventureWorksDW2025.dbo.FactInternetSales))
    UNION ALL SELECT 'BASE-SRC-02c', 'Internet SUM(TotalProductCost)', NULL, CONVERT(varchar(40), (SELECT SUM(CAST(TotalProductCost AS decimal(19,4))) FROM AdventureWorksDW2025.dbo.FactInternetSales))
    UNION ALL SELECT 'BASE-SRC-02d', 'Reseller SUM(OrderQuantity)', NULL, CONVERT(varchar(40), (SELECT SUM(CAST(OrderQuantity AS bigint)) FROM AdventureWorksDW2025.dbo.FactResellerSales))
    UNION ALL SELECT 'BASE-SRC-02e', 'Reseller SUM(SalesAmount)', NULL, CONVERT(varchar(40), (SELECT SUM(CAST(SalesAmount AS decimal(19,4))) FROM AdventureWorksDW2025.dbo.FactResellerSales))
    UNION ALL SELECT 'BASE-SRC-02f', 'Reseller SUM(TotalProductCost)', NULL, CONVERT(varchar(40), (SELECT SUM(CAST(TotalProductCost AS decimal(19,4))) FROM AdventureWorksDW2025.dbo.FactResellerSales))
) AS t
ORDER BY TestId;
