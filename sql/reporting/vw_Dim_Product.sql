/*
  vw_Dim_Product.sql
  Product dimension, one row per source product version (ProductKey preserved; join on key only, never by date). Hierarchy flattened. Version dates and standard cost excluded. Source codes decoded using the standard AdventureWorks code meanings (R/M/T/S, H/M/L, W/M/U); 'NA' and NULL become 'Not applicable'; products with no subcategory become 'Not categorized'.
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
CREATE OR ALTER VIEW reporting.vw_Dim_Product
AS
SELECT
    p.ProductKey                                                        AS [Product Key],
    p.ProductAlternateKey                                               AS [Product Code],
    p.EnglishProductName                                                AS [Product],
    COALESCE(NULLIF(p.ModelName, N''), N'Not applicable')               AS [Model],
    COALESCE(sc.EnglishProductSubcategoryName, N'Not categorized')      AS [Subcategory],
    COALESCE(pc.EnglishProductCategoryName, N'Not categorized')         AS [Category],
    CASE WHEN p.Color IS NULL OR p.Color = N'NA' THEN N'Not applicable' ELSE p.Color END AS [Color],
    CASE WHEN p.Size  IS NULL OR p.Size  = N'NA' THEN N'Not applicable' ELSE p.Size  END AS [Size],
    CASE RTRIM(p.ProductLine) WHEN N'R' THEN N'Road' WHEN N'M' THEN N'Mountain' WHEN N'T' THEN N'Touring' WHEN N'S' THEN N'Standard'
         ELSE COALESCE(RTRIM(p.ProductLine), N'Not applicable') END    AS [Product Line],
    CASE RTRIM(p.Class) WHEN N'H' THEN N'High' WHEN N'M' THEN N'Medium' WHEN N'L' THEN N'Low'
         ELSE COALESCE(RTRIM(p.Class), N'Not applicable') END           AS [Class],
    CASE RTRIM(p.Style) WHEN N'W' THEN N'Women''s' WHEN N'M' THEN N'Men''s' WHEN N'U' THEN N'Universal'
         ELSE COALESCE(RTRIM(p.Style), N'Not applicable') END           AS [Style]
FROM AdventureWorksDW2025.dbo.DimProduct AS p
LEFT JOIN AdventureWorksDW2025.dbo.DimProductSubcategory AS sc ON sc.ProductSubcategoryKey = p.ProductSubcategoryKey
LEFT JOIN AdventureWorksDW2025.dbo.DimProductCategory    AS pc ON pc.ProductCategoryKey    = sc.ProductCategoryKey;
GO
