/*
  40_model_reconciliation.sql   (G2: BASE-01..BASE-04)
  Independent reconciliation of the semantic-model base measures. READ ONLY.
  Reads ONLY the original AdventureWorksDW2025 tables (FactInternetSales, FactResellerSales,
  DimSalesTerritory, DimProduct, DimProductSubcategory, DimProductCategory). Does NOT use
  AdventureWorks_Reporting views. Orders = COUNT(DISTINCT SalesOrderNumber) per channel;
  Active entities = distinct CustomerKey (Internet) + distinct ResellerKey (Reseller).
  Section 1: one row per filter context (compare with the DAX results in docs/validation.md section 9.2).
  Section 2: non-additivity of distinct counts across months and categories.
  A context with no source rows returns no row in section 1 (the model returns BLANK, not 0).
*/
SET NOCOUNT ON;
USE AdventureWorksDW2025;
GO
WITH L AS (
    SELECT N'Internet' AS ch, CAST(f.OrderDate AS date) AS od, f.SalesOrderNumber AS son,
           CONCAT(N'C', f.CustomerKey) AS ent, N'Consumer' AS ctype, f.SalesTerritoryKey AS tk, f.ProductKey AS pk,
           CAST(f.OrderQuantity AS int) AS q, f.SalesAmount AS sa, f.TotalProductCost AS tc
    FROM dbo.FactInternetSales AS f
    UNION ALL
    SELECT N'Reseller', CAST(f.OrderDate AS date), f.SalesOrderNumber,
           CONCAT(N'R', f.ResellerKey), N'Reseller', f.SalesTerritoryKey, f.ProductKey,
           CAST(f.OrderQuantity AS int), f.SalesAmount, f.TotalProductCost
    FROM dbo.FactResellerSales AS f
), X AS (
    SELECT L.*, t.SalesTerritoryCountry AS tcountry, t.SalesTerritoryGroup AS tgroup,
           COALESCE(pc.EnglishProductCategoryName, N'Not categorized') AS cat
    FROM L
    JOIN dbo.DimSalesTerritory AS t ON t.SalesTerritoryKey = L.tk
    LEFT JOIN dbo.DimProduct AS p ON p.ProductKey = L.pk
    LEFT JOIN dbo.DimProductSubcategory AS sc ON sc.ProductSubcategoryKey = p.ProductSubcategoryKey
    LEFT JOIN dbo.DimProductCategory AS pc ON pc.ProductCategoryKey = sc.ProductCategoryKey
), Y AS (
    SELECT N'01 All history' AS ctx, * FROM X
    UNION ALL SELECT N'02 Channel = Internet', * FROM X WHERE ch = N'Internet'
    UNION ALL SELECT N'03 Channel = Reseller', * FROM X WHERE ch = N'Reseller'
    UNION ALL SELECT N'04 Calendar month Nov 2013', * FROM X WHERE od >= '20131101' AND od <= '20131130'
    UNION ALL SELECT N'05 Sales Territory Country = United States', * FROM X WHERE tcountry = N'United States'
    UNION ALL SELECT N'06 Category = Bikes', * FROM X WHERE cat = N'Bikes'
    UNION ALL SELECT N'07 Reseller + Bikes + Group Europe + FY2013', * FROM X
        WHERE ch = N'Reseller' AND cat = N'Bikes' AND tgroup = N'Europe' AND od >= '20120701' AND od <= '20130630'
    UNION ALL SELECT N'08 Reseller FY2014 P01-P05 (negative GP)', * FROM X
        WHERE ch = N'Reseller' AND od >= '20130701' AND od <= '20131130'
    UNION ALL SELECT N'09 Internet + Customer Type = Reseller (empty)', * FROM X WHERE ch = N'Internet' AND ctype = N'Reseller'
    UNION ALL SELECT N'10 Calendar month Feb 2014 (no data)', * FROM X WHERE od >= '20140201' AND od <= '20140228'
    UNION ALL SELECT N'11 Reseller + Customer Type = Consumer (empty)', * FROM X WHERE ch = N'Reseller' AND ctype = N'Consumer'
)
SELECT ctx,
       CAST(SUM(CAST(sa AS decimal(38,4))) AS decimal(38,4))                        AS NetSales,
       CAST(SUM(CAST(tc AS decimal(38,4))) AS decimal(38,4))                        AS StandardProductCost,
       CAST(SUM(CAST(sa AS decimal(38,4))) - SUM(CAST(tc AS decimal(38,4))) AS decimal(38,4)) AS GrossProfit,
       CAST((SUM(CAST(sa AS float)) - SUM(CAST(tc AS float))) / NULLIF(SUM(CAST(sa AS float)), 0) AS decimal(18,10)) AS GrossMarginPct,
       COUNT(DISTINCT CONCAT(ch, son))                                              AS Orders,
       SUM(q)                                                                       AS UnitsSold,
       COUNT(DISTINCT ent)                                                          AS ActiveCustomers,
       COUNT(DISTINCT CASE WHEN ctype = N'Consumer' THEN ent END)                   AS ActiveConsumers,
       COUNT(DISTINCT CASE WHEN ctype = N'Reseller' THEN ent END)                   AS ActiveResellers
FROM Y
GROUP BY ctx
ORDER BY ctx;
GO
-- Section 2: non-additive distinct counts. Sum of per-group distinct counts vs the overall distinct count.
WITH L AS (
    SELECT CAST(f.OrderDate AS date) AS od, CONCAT(N'I', f.SalesOrderNumber) AS son, CONCAT(N'C', f.CustomerKey) AS ent, f.ProductKey AS pk FROM dbo.FactInternetSales AS f
    UNION ALL
    SELECT CAST(f.OrderDate AS date), CONCAT(N'R', f.SalesOrderNumber), CONCAT(N'R', f.ResellerKey), f.ProductKey FROM dbo.FactResellerSales AS f
), M AS (
    SELECT YEAR(od) * 100 + MONTH(od) AS m, COUNT(DISTINCT son) AS o, COUNT(DISTINCT ent) AS c FROM L GROUP BY YEAR(od) * 100 + MONTH(od)
), K AS (
    SELECT COALESCE(pc.EnglishProductCategoryName, N'Not categorized') AS cat, COUNT(DISTINCT son) AS o, COUNT(DISTINCT ent) AS c
    FROM L LEFT JOIN dbo.DimProduct AS p ON p.ProductKey = L.pk
           LEFT JOIN dbo.DimProductSubcategory AS sc ON sc.ProductSubcategoryKey = p.ProductSubcategoryKey
           LEFT JOIN dbo.DimProductCategory AS pc ON pc.ProductCategoryKey = sc.ProductCategoryKey
    GROUP BY COALESCE(pc.EnglishProductCategoryName, N'Not categorized')
)
SELECT N'Calendar months' AS grouping, COUNT(*) AS groups, SUM(o) AS SumOfOrders, SUM(c) AS SumOfActiveCustomers,
       (SELECT COUNT(DISTINCT son) FROM L) AS TotalOrders, (SELECT COUNT(DISTINCT ent) FROM L) AS TotalActiveCustomers FROM M
UNION ALL
SELECT N'Product categories', COUNT(*), SUM(o), SUM(c),
       (SELECT COUNT(DISTINCT son) FROM L), (SELECT COUNT(DISTINCT ent) FROM L) FROM K;
GO
