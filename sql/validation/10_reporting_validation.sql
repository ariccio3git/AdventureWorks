/*
  10_reporting_validation.sql        STATUS: NOT EXECUTED (requires deployment)
  PURPOSE  Gate G1 checks on the deployed reporting layer: SRC-01..04, KEY-02..06,
           DATE-01..03, CFG-01..03. Read-only.
  INDEPENDENCE  "Expected" values are computed from the ORIGINAL AdventureWorksDW2025 tables
           (three-part names), never from reporting views. "Actual" comes from the views/config.
  CONTEXT  AdventureWorks_Reporting.
  RUN      sqlcmd -S localhost -E -C -b -W -d AdventureWorks_Reporting -i sql/validation/10_reporting_validation.sql
  RESULT   PASS / FAIL where an expected value exists; INFO rows are recorded for comparison (KEY-05).
*/
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
IF DB_NAME() <> N'AdventureWorks_Reporting'
BEGIN
    RAISERROR(N'Run this script in AdventureWorks_Reporting (use -d). Aborting.', 16, 1);
    SET NOEXEC ON;
END
GO

SELECT TestId, [Check], Expected, Actual,
       CASE WHEN Expected IS NULL THEN 'INFO' WHEN Actual = Expected THEN 'PASS' ELSE 'FAIL' END AS Result
FROM (
    -- SRC-01 row counts by channel
    SELECT 'SRC-01a' AS TestId, 'Internet rows: source vs vw_Fact_Sales' AS [Check],
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.FactInternetSales)) AS Expected,
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM reporting.vw_Fact_Sales WHERE [Sales Channel Key] = 1)) AS Actual
    UNION ALL SELECT 'SRC-01b', 'Reseller rows: source vs vw_Fact_Sales',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.FactResellerSales)),
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM reporting.vw_Fact_Sales WHERE [Sales Channel Key] = 2))
    -- SRC-02 sums by channel
    UNION ALL SELECT 'SRC-02a', 'Internet quantity / sales / cost: source',
           (SELECT CONCAT(SUM(CAST(OrderQuantity AS bigint)), ' / ', SUM(CAST(SalesAmount AS decimal(19,4))), ' / ', SUM(CAST(TotalProductCost AS decimal(19,4)))) FROM AdventureWorksDW2025.dbo.FactInternetSales),
           (SELECT CONCAT(SUM(CAST([Order Quantity] AS bigint)), ' / ', SUM(CAST([Sales Amount] AS decimal(19,4))), ' / ', SUM(CAST([Total Product Cost] AS decimal(19,4)))) FROM reporting.vw_Fact_Sales WHERE [Sales Channel Key] = 1)
    UNION ALL SELECT 'SRC-02b', 'Reseller quantity / sales / cost: source',
           (SELECT CONCAT(SUM(CAST(OrderQuantity AS bigint)), ' / ', SUM(CAST(SalesAmount AS decimal(19,4))), ' / ', SUM(CAST(TotalProductCost AS decimal(19,4)))) FROM AdventureWorksDW2025.dbo.FactResellerSales),
           (SELECT CONCAT(SUM(CAST([Order Quantity] AS bigint)), ' / ', SUM(CAST([Sales Amount] AS decimal(19,4))), ' / ', SUM(CAST([Total Product Cost] AS decimal(19,4)))) FROM reporting.vw_Fact_Sales WHERE [Sales Channel Key] = 2)
    -- SRC-03 grain
    UNION ALL SELECT 'SRC-03', 'Duplicate (channel, order, line) in vw_Fact_Sales', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM (SELECT 1 AS x FROM reporting.vw_Fact_Sales GROUP BY [Sales Channel Key], [Source Sales Order Number], [Source Order Line Number] HAVING COUNT(*) > 1) d))
    -- KEY-01c order-number format as seen through the reporting view
    UNION ALL SELECT 'KEY-01c', 'vw_Fact_Sales order numbers not SO + 5 digits (incl. NULL)', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM reporting.vw_Fact_Sales WHERE [Source Sales Order Number] IS NULL OR [Source Sales Order Number] NOT LIKE N'SO[0-9][0-9][0-9][0-9][0-9]'))
    -- SRC-04 dimension row counts
    UNION ALL SELECT 'SRC-04a', 'Product rows', CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.DimProduct)), CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM reporting.vw_Dim_Product))
    UNION ALL SELECT 'SRC-04b', 'Customer rows (consumers + resellers)', CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.DimCustomer) + (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.DimReseller)), CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM reporting.vw_Dim_Customer))
    UNION ALL SELECT 'SRC-04c', 'Territory rows (source excluding key 11, documented exclusion)', CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.DimSalesTerritory WHERE SalesTerritoryKey <> 11)), CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM reporting.vw_Dim_SalesTerritory))
    UNION ALL SELECT 'SRC-04d', 'Sales channel rows', '2', CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM reporting.vw_Dim_SalesChannel))

    -- KEY-02 Order Key
    UNION ALL SELECT 'KEY-02a', 'Distinct channel-qualified orders (source) vs distinct Order Keys (view)',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM (SELECT 1 AS c, SalesOrderNumber FROM AdventureWorksDW2025.dbo.FactInternetSales GROUP BY SalesOrderNumber UNION ALL SELECT 2, SalesOrderNumber FROM AdventureWorksDW2025.dbo.FactResellerSales GROUP BY SalesOrderNumber) o)),
           CONVERT(varchar(40), (SELECT COUNT_BIG(DISTINCT [Order Key]) FROM reporting.vw_Fact_Sales))
    UNION ALL SELECT 'KEY-02b', 'Order Keys shared by more than one qualified order', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM (SELECT [Order Key] FROM reporting.vw_Fact_Sales GROUP BY [Order Key] HAVING COUNT(DISTINCT CONCAT([Sales Channel Key], N'|', [Source Sales Order Number])) > 1) d))
    UNION ALL SELECT 'KEY-02c', 'Qualified orders with more than one Order Key (key repeats across lines)', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM (SELECT 1 AS x FROM reporting.vw_Fact_Sales GROUP BY [Sales Channel Key], [Source Sales Order Number] HAVING COUNT(DISTINCT [Order Key]) > 1) d))
    UNION ALL SELECT 'KEY-02d', 'NULL Order Keys', '0', CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM reporting.vw_Fact_Sales WHERE [Order Key] IS NULL))
    UNION ALL SELECT 'KEY-02e', 'Order Key parity violates channel (Internet even, Reseller odd)', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM reporting.vw_Fact_Sales WHERE [Order Key] % 2 <> [Sales Channel Key] - 1))
    -- KEY-03 Customer Key
    UNION ALL SELECT 'KEY-03a', 'Distinct Customer Keys vs source entity rows',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.DimCustomer) + (SELECT COUNT_BIG(*) FROM AdventureWorksDW2025.dbo.DimReseller)),
           CONVERT(varchar(40), (SELECT COUNT_BIG(DISTINCT [Customer Key]) FROM reporting.vw_Dim_Customer))
    UNION ALL SELECT 'KEY-03b', 'Consumer keys even / reseller keys odd / NULL keys: violations', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM reporting.vw_Dim_Customer WHERE [Customer Key] IS NULL OR ([Customer Type] = N'Consumer' AND [Customer Key] % 2 <> 0) OR ([Customer Type] = N'Reseller' AND [Customer Key] % 2 <> 1)))
    UNION ALL SELECT 'KEY-03c', 'Dim_Customer Customer Key reverses to type + source key (mismatches)', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM reporting.vw_Dim_Customer WHERE ([Customer Type] = N'Consumer' AND [Customer Key] <> CAST([Source Entity Key] AS bigint) * 2) OR ([Customer Type] = N'Reseller' AND [Customer Key] <> CAST([Source Entity Key] AS bigint) * 2 + 1)))
    -- KEY-04 referential integrity (fact to dimension views)
    UNION ALL SELECT 'KEY-04a', 'Fact Customer Keys not in vw_Dim_Customer', '0', CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM reporting.vw_Fact_Sales f WHERE NOT EXISTS (SELECT 1 FROM reporting.vw_Dim_Customer d WHERE d.[Customer Key] = f.[Customer Key])))
    UNION ALL SELECT 'KEY-04b', 'Fact Product Keys not in vw_Dim_Product', '0', CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM reporting.vw_Fact_Sales f WHERE NOT EXISTS (SELECT 1 FROM reporting.vw_Dim_Product d WHERE d.[Product Key] = f.[Product Key])))
    UNION ALL SELECT 'KEY-04c', 'Fact Sales Territory Keys not in vw_Dim_SalesTerritory (proves key 11 exclusion is safe)', '0', CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM reporting.vw_Fact_Sales f WHERE NOT EXISTS (SELECT 1 FROM reporting.vw_Dim_SalesTerritory d WHERE d.[Sales Territory Key] = f.[Sales Territory Key])))
    UNION ALL SELECT 'KEY-04d', 'Fact Sales Channel Keys not in vw_Dim_SalesChannel', '0', CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM reporting.vw_Fact_Sales f WHERE NOT EXISTS (SELECT 1 FROM reporting.vw_Dim_SalesChannel d WHERE d.[Sales Channel Key] = f.[Sales Channel Key])))
    UNION ALL SELECT 'KEY-04e', 'Fact Order Dates not in vw_Dim_Date', '0', CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM reporting.vw_Fact_Sales f WHERE NOT EXISTS (SELECT 1 FROM reporting.vw_Dim_Date d WHERE d.[Date] = f.[Order Date])))
    UNION ALL SELECT 'KEY-04f', 'Duplicate keys on the one side of any relationship', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) - COUNT_BIG(DISTINCT [Product Key]) FROM reporting.vw_Dim_Product) + (SELECT COUNT_BIG(*) - COUNT_BIG(DISTINCT [Sales Territory Key]) FROM reporting.vw_Dim_SalesTerritory) + (SELECT COUNT_BIG(*) - COUNT_BIG(DISTINCT [Date]) FROM reporting.vw_Dim_Date) + (SELECT COUNT_BIG(*) - COUNT_BIG(DISTINCT [Sales Channel Key]) FROM reporting.vw_Dim_SalesChannel))
    -- KEY-05 stability: record this fingerprint; after a second deployment or refresh it must be identical.
    UNION ALL SELECT 'KEY-05', 'Key fingerprint (compare across deployments/refreshes)', NULL,
           (SELECT CONCAT(COUNT_BIG(*), ' | ', SUM(CAST([Order Key] AS bigint)), ' | ', SUM([Customer Key]), ' | ', CHECKSUM_AGG(CHECKSUM([Order Key], [Customer Key], [Product Key], [Sales Territory Key]))) FROM reporting.vw_Fact_Sales)
    -- KEY-06 source keys preserved
    UNION ALL SELECT 'KEY-06a', 'Product keys differing from source (either direction)', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM (SELECT ProductKey FROM AdventureWorksDW2025.dbo.DimProduct EXCEPT SELECT [Product Key] FROM reporting.vw_Dim_Product) a) + (SELECT COUNT_BIG(*) FROM (SELECT [Product Key] FROM reporting.vw_Dim_Product EXCEPT SELECT ProductKey FROM AdventureWorksDW2025.dbo.DimProduct) b))
    UNION ALL SELECT 'KEY-06b', 'Fact territory / product keys differing from source facts', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM (SELECT SalesTerritoryKey, ProductKey, SalesOrderNumber, SalesOrderLineNumber FROM AdventureWorksDW2025.dbo.FactInternetSales EXCEPT SELECT [Sales Territory Key], [Product Key], [Source Sales Order Number], [Source Order Line Number] FROM reporting.vw_Fact_Sales WHERE [Sales Channel Key] = 1) a) + (SELECT COUNT_BIG(*) FROM (SELECT SalesTerritoryKey, ProductKey, SalesOrderNumber, SalesOrderLineNumber FROM AdventureWorksDW2025.dbo.FactResellerSales EXCEPT SELECT [Sales Territory Key], [Product Key], [Source Sales Order Number], [Source Order Line Number] FROM reporting.vw_Fact_Sales WHERE [Sales Channel Key] = 2) b))
    UNION ALL SELECT 'KEY-06c', 'Fact Order Date differs from source OrderDate', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM reporting.vw_Fact_Sales f JOIN AdventureWorksDW2025.dbo.FactInternetSales s ON f.[Sales Channel Key] = 1 AND s.SalesOrderNumber = f.[Source Sales Order Number] AND s.SalesOrderLineNumber = f.[Source Order Line Number] WHERE f.[Order Date] <> CAST(s.OrderDate AS date)) + (SELECT COUNT_BIG(*) FROM reporting.vw_Fact_Sales f JOIN AdventureWorksDW2025.dbo.FactResellerSales s ON f.[Sales Channel Key] = 2 AND s.SalesOrderNumber = f.[Source Sales Order Number] AND s.SalesOrderLineNumber = f.[Source Order Line Number] WHERE f.[Order Date] <> CAST(s.OrderDate AS date)))

    -- DATE-01..03
    UNION ALL SELECT 'DATE-01a', 'Rows / min / max / duplicates', '3652 / 2005-01-01 / 2014-12-31 / 0',
           (SELECT CONCAT(COUNT_BIG(*), ' / ', MIN([Date]), ' / ', MAX([Date]), ' / ', COUNT_BIG(*) - COUNT_BIG(DISTINCT [Date])) FROM reporting.vw_Dim_Date)
    UNION ALL SELECT 'DATE-01b', 'Gaps (days in range minus rows)', '0', CONVERT(varchar(40), (SELECT DATEDIFF(DAY, MIN([Date]), MAX([Date])) + 1 - COUNT_BIG(*) FROM reporting.vw_Dim_Date))
    UNION ALL SELECT 'DATE-02a', 'Spot checks 2013-11-30 / 2013-07-01 / 2013-06-30', 'FY2014 Q2 P05 | FY2014 Q1 P01 | FY2013 Q4 P12',
           (SELECT CONCAT(MAX(CASE WHEN [Date] = '20131130' THEN CONCAT([Fiscal Year], ' ', [Fiscal Quarter], ' ', [Fiscal Period]) END), ' | ',
                          MAX(CASE WHEN [Date] = '20130701' THEN CONCAT([Fiscal Year], ' ', [Fiscal Quarter], ' ', [Fiscal Period]) END), ' | ',
                          MAX(CASE WHEN [Date] = '20130630' THEN CONCAT([Fiscal Year], ' ', [Fiscal Quarter], ' ', [Fiscal Period]) END)) FROM reporting.vw_Dim_Date)
    UNION ALL SELECT 'DATE-02b', 'Fiscal year / period disagreeing with independent derivation (date + 6 months)', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM reporting.vw_Dim_Date WHERE [Fiscal Year Number] <> YEAR(DATEADD(MONTH, 6, [Date])) OR [Fiscal Period Number] <> MONTH(DATEADD(MONTH, 6, [Date])) OR [Fiscal Quarter Number] <> (MONTH(DATEADD(MONTH, 6, [Date])) + 2) / 3 OR [Fiscal Year Start] <> DATEFROMPARTS(YEAR(DATEADD(MONTH, 6, [Date])) - 1, 7, 1)))
    UNION ALL SELECT 'DATE-03a', 'Week of 2013-11-30: start / weekday number', '2013-11-25 / 6',
           (SELECT CONCAT([Week Start Date], ' / ', [Weekday Number]) FROM reporting.vw_Dim_Date WHERE [Date] = '20131130')
    UNION ALL SELECT 'DATE-03b', 'Week starts that are not a Monday (anchor 2013-11-25 is a Monday) or weeks not 7 days', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM reporting.vw_Dim_Date WHERE DATEDIFF(DAY, '20131125', [Week Start Date]) % 7 <> 0 OR DATEDIFF(DAY, [Week Start Date], [Week End Date]) <> 6 OR [Date] NOT BETWEEN [Week Start Date] AND [Week End Date]))
    UNION ALL SELECT 'DATE-03c', 'Date Key not yyyymmdd of Date', '0', CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM reporting.vw_Dim_Date WHERE [Date Key] <> YEAR([Date]) * 10000 + MONTH([Date]) * 100 + DAY([Date])))

    -- CFG-01..03
    UNION ALL SELECT 'CFG-01', 'Active cutoff rows / date', '1 / 2013-11-30',
           (SELECT CONCAT(COUNT_BIG(*), ' / ', MAX(CutoffDate)) FROM config.ReportingCutoff WHERE IsActive = 1)
    UNION ALL SELECT 'CFG-02a', 'Executive-selectable dates: count / min / max', '12 / 2012-12-31 / 2013-11-30',
           (SELECT CONCAT(COUNT_BIG(*), ' / ', MIN([As Of Date]), ' / ', MAX([As Of Date])) FROM reporting.vw_Param_AsOfDate WHERE [Executive Overview Selectable] = 1)
    UNION ALL SELECT 'CFG-02b', 'vw_Param_AsOfDate dates after the active cutoff', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM reporting.vw_Param_AsOfDate p WHERE p.[As Of Date] > (SELECT CutoffDate FROM config.ReportingCutoff WHERE IsActive = 1)))
    UNION ALL SELECT 'CFG-02c', 'Executive-selectable dates that are not month-ends', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM reporting.vw_Param_AsOfDate WHERE [Executive Overview Selectable] = 1 AND [As Of Date] <> EOMONTH([As Of Date])))
    UNION ALL SELECT 'CFG-03a', 'Active rules that are not Approved / active coverage rows not Approved / deferred profiles with a date', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM config.ComparisonRule WHERE IsActive = 1 AND ApprovalStatus <> 'Approved') + (SELECT COUNT_BIG(*) FROM config.CoverageBoundary WHERE IsActive = 1 AND ValidationStatus <> 'Approved') + (SELECT COUNT_BIG(*) FROM config.DateSelectionProfile WHERE ApprovalStatus = 'Deferred' AND EarliestSelectableDate IS NOT NULL))
    UNION ALL SELECT 'CFG-05a', 'Warning-only policy: active rules that suppress', '0',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM config.ComparisonRule WHERE IsActive = 1 AND Action <> 'Warn'))
    UNION ALL SELECT 'CFG-05b', 'Active rules / inactive history rows of the former suppression rules', '11 / 4',
           (SELECT CONCAT(SUM(CASE WHEN IsActive = 1 THEN 1 ELSE 0 END), ' / ', SUM(CASE WHEN IsActive = 0 AND Action = 'Suppress' AND RuleCode LIKE '%[_]V1' THEN 1 ELSE 0 END)) FROM config.ComparisonRule)
    UNION ALL SELECT 'CFG-03b', 'Row counts: events / rules (incl. history) / metrics / profiles / coverage rows (placeholders + approved)', '5 / 16 / 24 / 3 / 4',
           (SELECT CONCAT((SELECT COUNT_BIG(*) FROM config.SourceDataEvent), ' / ', (SELECT COUNT_BIG(*) FROM config.ComparisonRule), ' / ', (SELECT COUNT_BIG(*) FROM config.MetricCatalog), ' / ', (SELECT COUNT_BIG(*) FROM config.DateSelectionProfile), ' / ', (SELECT COUNT_BIG(*) FROM config.CoverageBoundary)))
    UNION ALL SELECT 'CFG-03c', 'Approved and active: displaced posting + two coverage rules', '3',
           CONVERT(varchar(40), (SELECT COUNT_BIG(*) FROM config.ComparisonRule WHERE RuleCode IN ('DISPLACED_POSTING', 'OUTSIDE_COVERAGE', 'OUTSIDE_COVERAGE_INTERNET') AND ApprovalStatus = 'Approved' AND IsActive = 1))
    UNION ALL SELECT 'CFG-04a', 'Active coverage boundaries by channel', 'Internet 2011-01-01..2013-12-31; Reseller 2011-01-01..2013-11-30',
           CONVERT(varchar(100), (SELECT STRING_AGG(CONCAT(SalesChannel, ' ', CoverageStartDate, '..', CoverageEndDate), '; ') WITHIN GROUP (ORDER BY SalesChannel) FROM config.CoverageBoundary WHERE IsActive = 1))
    UNION ALL SELECT 'CFG-04b', 'Displaced-posting flags: set to 1 / Active Consumers set to 0 / still NULL', '17 / 1 / 0',
           (SELECT CONCAT(SUM(CASE WHEN IsDisplacedPostingAffected = 1 THEN 1 ELSE 0 END), ' / ', SUM(CASE WHEN IsDisplacedPostingAffected = 0 AND MetricCode = 'ACTIVE_CONSUMERS' THEN 1 ELSE 0 END), ' / ', SUM(CASE WHEN IsDisplacedPostingAffected IS NULL THEN 1 ELSE 0 END)) FROM config.MetricCatalog)
    UNION ALL SELECT 'CFG-06', 'Metric channel scope: metrics not scoped to All', 'ACTIVE_CONSUMERS=Internet; ACTIVE_RESELLERS=Reseller; NET_SALES_PER_ACTIVE_CUSTOMER=Internet; NEW_ACCOUNTS=Reseller; NEW_CUSTOMERS=Internet; ORDERS_PER_ACTIVE_CUSTOMER=Internet; QUOTA_ATTAINMENT=Reseller; QUOTA_ELIGIBLE_SALES=Reseller; QUOTA_VARIANCE=Reseller; REACTIVATED_ACCOUNTS=Reseller; RETURNING_ACCOUNTS=Reseller; RETURNING_CUSTOMER_SHARE=Internet; RETURNING_CUSTOMERS=Internet; SALES_QUOTA=Reseller',
           (SELECT STRING_AGG(CONCAT(MetricCode, '=', MetricChannelScope), '; ') WITHIN GROUP (ORDER BY MetricCode) FROM config.MetricCatalog WHERE MetricChannelScope <> 'All')
    UNION ALL SELECT 'CFG-03d', 'Displaced-posting events vs approved list (recorded -> suspected month)', '2011-03-01>2011-02-01; 2011-05-01>2011-04-01; 2011-07-01>2011-06-01; 2011-08-01>2011-07-01',
           (SELECT STRING_AGG(CONCAT(RecordedDate, '>', SuspectedAttributableMonth), '; ') WITHIN GROUP (ORDER BY RecordedDate) FROM config.SourceDataEvent WHERE EventType = 'DisplacedPosting')
) AS t
ORDER BY TestId;
GO
