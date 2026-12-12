/*
  vw_Fact_Sales.sql
  Sales fact, order-line grain per channel (Internet + Reseller). Natural grain: [Sales Channel Key] + [Source Sales Order Number] + [Source Order Line Number]. Order Key = numeric part of SalesOrderNumber * 2 (+1 for Reseller); the numeric part is only extracted when the order number is exactly SO + 5 digits; any other value (wrong prefix, length, non-digits, NULL) forces a conversion error that names the value, so the refresh fails loudly instead of producing a wrong key (no TRY_CAST); Order Key repeats across the lines of an order. Original order dates preserved. [Source ...] columns are for audit and reconciliation. [Employee Key] is the credited salesperson recorded on each reseller line; -1 (the "Not applicable" member of vw_Dim_Employee) on Internet lines.
  CONTEXT  AdventureWorks_Reporting. Source access: SELECT only, three-part names.
*/
USE [AdventureWorks_Reporting];
GO
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
IF DB_NAME() <> N'AdventureWorks_Reporting'
BEGIN
    RAISERROR(N'Wrong database context. Aborting: later batches will not execute.', 16, 1);
    SET NOEXEC ON;
END
GO
CREATE OR ALTER VIEW reporting.vw_Fact_Sales
AS
SELECT
    1                                                            AS [Sales Channel Key],
    CAST(f.OrderDate AS date)                                    AS [Order Date],
    f.ProductKey                                                 AS [Product Key],
    f.SalesTerritoryKey                                          AS [Sales Territory Key],
    CAST(f.CustomerKey AS bigint) * 2                            AS [Customer Key],
    CAST(CASE WHEN f.SalesOrderNumber LIKE N'SO[0-9][0-9][0-9][0-9][0-9]' THEN SUBSTRING(f.SalesOrderNumber, 3, 5) ELSE CONCAT(N'Malformed SalesOrderNumber: ', f.SalesOrderNumber) END AS int) * 2 AS [Order Key],
    CAST(f.OrderQuantity AS int)                                 AS [Order Quantity],
    f.SalesAmount                                                AS [Sales Amount],
    f.TotalProductCost                                           AS [Total Product Cost],
    f.SalesOrderNumber                                           AS [Source Sales Order Number],
    CAST(f.SalesOrderLineNumber AS int)                          AS [Source Order Line Number],
    f.CustomerKey                                                AS [Source Entity Key],
    f.OrderDateKey                                               AS [Source Order Date Key],
    -1                                                           AS [Employee Key]
FROM AdventureWorksDW2025.dbo.FactInternetSales AS f
UNION ALL
SELECT
    2,
    CAST(f.OrderDate AS date),
    f.ProductKey,
    f.SalesTerritoryKey,
    CAST(f.ResellerKey AS bigint) * 2 + 1,
    CAST(CASE WHEN f.SalesOrderNumber LIKE N'SO[0-9][0-9][0-9][0-9][0-9]' THEN SUBSTRING(f.SalesOrderNumber, 3, 5) ELSE CONCAT(N'Malformed SalesOrderNumber: ', f.SalesOrderNumber) END AS int) * 2 + 1,
    CAST(f.OrderQuantity AS int),
    f.SalesAmount,
    f.TotalProductCost,
    f.SalesOrderNumber,
    CAST(f.SalesOrderLineNumber AS int),
    f.ResellerKey,
    f.OrderDateKey,
    f.EmployeeKey
FROM AdventureWorksDW2025.dbo.FactResellerSales AS f;
GO
