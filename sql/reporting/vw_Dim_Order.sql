/*
  vw_Dim_Order.sql
  Order dimension, one row per channel-qualified sales order (Internet and Reseller). Key [Order Key] uses the same
  encoding as vw_Fact_Sales (numeric part of SalesOrderNumber * 2, +1 for Reseller; malformed numbers fail loudly), so
  it relates one-to-many to Fact_Sales[Order Key] and filters order lines with every existing slicer intact.
  Sequencing is per type-qualified purchasing entity ([Customer Key], same encoding as vw_Dim_Customer), ordered by
  order date then SalesOrderNumber, so same-day orders are sequenced deterministically.
  NO FUTURE LEAKAGE: every column depends only on the purchasing entity's orders on or before the row's own order date
  (ROW_NUMBER, LAG and FIRST_VALUE with a ROWS UNBOUNDED PRECEDING frame). Nothing here (lifetime orders, last order,
  repeat flag, segment) looks forward, so the view is independent of the reporting cutoff: later orders never change
  an earlier row. Reporting windows and the cutoff are applied by the model's date logic.
  [Order Type] uses the active config.CustomerThreshold 'Inactivity' boundary (days since prior order); a missing or
  duplicated threshold row raises a conversion error instead of returning a wrong type.
  The grouping keeps order number, purchasing entity and date together: an order with more than one entity or date
  would produce duplicate [Order Key] rows and fail the grain test and the model relationship (source checks: 0).
  [Customer Key] and [Sales Channel Key] are attributes for audit and validation, not relationship keys (avoids a
  second filter path to Fact_Sales).
  RESELLER COLUMNS (Step 29.2, NULL on Internet rows)  [Months Since Prior Order] counts calendar months between order
  months. [Is Reactivation Order] = 1 when that count reaches the active config.ResellerAccountThreshold
  'Reactivation' bound (7, i.e. more than 6 months). [Order Type] is unchanged and is not meaningful for resellers,
  who order about quarterly.
  CONTEXT  AdventureWorks_Reporting. Source access: SELECT only, three-part names. Depends on config.CustomerThreshold and config.ResellerAccountThreshold.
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
CREATE OR ALTER VIEW reporting.vw_Dim_Order
AS
WITH OrderHeader AS
(
    SELECT 1 AS SalesChannelKey, f.SalesOrderNumber, CAST(f.CustomerKey AS bigint) * 2 AS CustomerKey, CAST(f.OrderDate AS date) AS OrderDate
    FROM AdventureWorksDW2025.dbo.FactInternetSales AS f
    GROUP BY f.SalesOrderNumber, f.CustomerKey, CAST(f.OrderDate AS date)
    UNION ALL
    SELECT 2, f.SalesOrderNumber, CAST(f.ResellerKey AS bigint) * 2 + 1, CAST(f.OrderDate AS date)
    FROM AdventureWorksDW2025.dbo.FactResellerSales AS f
    GROUP BY f.SalesOrderNumber, f.ResellerKey, CAST(f.OrderDate AS date)
),
Sequenced AS
(
    SELECT
        h.SalesChannelKey, h.SalesOrderNumber, h.CustomerKey, h.OrderDate,
        ROW_NUMBER()  OVER (PARTITION BY h.CustomerKey ORDER BY h.OrderDate, h.SalesOrderNumber)                AS OrderSequence,
        LAG(h.OrderDate) OVER (PARTITION BY h.CustomerKey ORDER BY h.OrderDate, h.SalesOrderNumber)             AS PriorOrderDate,
        FIRST_VALUE(h.OrderDate) OVER (PARTITION BY h.CustomerKey ORDER BY h.OrderDate, h.SalesOrderNumber
                                       ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)                         AS FirstOrderDate
    FROM OrderHeader AS h
),
Inactivity AS
(
    SELECT COUNT(*) AS RowsFound, MIN(t.LowerBound) AS LowerBound
    FROM config.CustomerThreshold AS t
    WHERE t.ThresholdType = 'Inactivity' AND t.IsActive = 1
),
Reactivation AS
(
    SELECT COUNT(*) AS RowsFound, MIN(t.LowerBound) AS LowerBound
    FROM config.ResellerAccountThreshold AS t
    WHERE t.ThresholdType = 'Reactivation' AND t.IsActive = 1
)
SELECT
    CAST(CASE WHEN s.SalesOrderNumber LIKE N'SO[0-9][0-9][0-9][0-9][0-9]' THEN SUBSTRING(s.SalesOrderNumber, 3, 5) ELSE CONCAT(N'Malformed SalesOrderNumber: ', s.SalesOrderNumber) END AS int) * 2
        + (s.SalesChannelKey - 1)                                                        AS [Order Key],
    s.SalesChannelKey                                                                    AS [Sales Channel Key],
    s.CustomerKey                                                                        AS [Customer Key],
    s.OrderDate                                                                          AS [Order Date],
    CAST(s.OrderSequence AS int)                                                         AS [Order Sequence],
    CAST(CASE WHEN s.OrderSequence = 1 THEN 1 ELSE 0 END AS bit)                         AS [Is First Observed Order],
    s.FirstOrderDate                                                                     AS [First Observed Order Date],
    YEAR(s.FirstOrderDate)                                                               AS [First Observed Year],
    s.PriorOrderDate                                                                     AS [Prior Order Date],
    DATEDIFF(DAY, s.PriorOrderDate, s.OrderDate)                                         AS [Days Since Prior Order],
    CAST(CASE
        WHEN i.RowsFound <> 1 THEN CAST(CAST(N'Missing or duplicate active Inactivity threshold' AS int) AS nvarchar(40))
        WHEN s.OrderSequence = 1 THEN N'First observed order'
        WHEN DATEDIFF(DAY, s.PriorOrderDate, s.OrderDate) < i.LowerBound THEN CONCAT(N'Repeat within ', i.LowerBound - 1, N' days')
        ELSE CONCAT(N'Repeat after ', i.LowerBound - 1, N' days')
    END AS nvarchar(40))                                                                 AS [Order Type],
    CAST(CASE
        WHEN s.OrderSequence = 1 THEN 1
        WHEN DATEDIFF(DAY, s.PriorOrderDate, s.OrderDate) < i.LowerBound THEN 2
        ELSE 3
    END AS int)                                                                          AS [Order Type Sort],
    s.SalesOrderNumber                                                                   AS [Source Sales Order Number],
    CASE WHEN s.SalesChannelKey = 2 THEN DATEDIFF(MONTH, s.PriorOrderDate, s.OrderDate) END AS [Months Since Prior Order],
    CAST(CASE
        WHEN s.SalesChannelKey <> 2 THEN NULL
        WHEN ra.RowsFound <> 1 THEN CAST(N'Missing or duplicate active Reactivation threshold' AS int)
        WHEN DATEDIFF(MONTH, s.PriorOrderDate, s.OrderDate) >= ra.LowerBound THEN 1
        ELSE 0
    END AS bit)                                                                          AS [Is Reactivation Order]
/*@INTO*/
FROM Sequenced AS s
CROSS JOIN Inactivity AS i
CROSS JOIN Reactivation AS ra;
GO
