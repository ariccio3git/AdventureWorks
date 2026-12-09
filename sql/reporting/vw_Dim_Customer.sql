/*
  vw_Dim_Customer.sql
  Purchasing-entity dimension: consumers (DimCustomer) and resellers (DimReseller) in one key space. Customer Key = CustomerKey*2 (Consumer, even) or ResellerKey*2+1 (Reseller, odd), as bigint. Only name and geography are exposed; contact, birth, income and address fields are excluded. Source identifiers kept for audit.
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
CREATE OR ALTER VIEW reporting.vw_Dim_Customer
AS
SELECT
    CAST(c.CustomerKey AS bigint) * 2                                                AS [Customer Key],
    CAST(N'Consumer' AS nvarchar(20))                                                AS [Customer Type],
    CAST(LTRIM(RTRIM(CONCAT(c.FirstName, N' ', c.LastName))) AS nvarchar(200))       AS [Customer Name],
    CAST(N'Not applicable' AS nvarchar(50))                                          AS [Business Type],
    COALESCE(g.City, N'Unknown')                                                     AS [City],
    COALESCE(g.StateProvinceName, N'Unknown')                                        AS [State Province],
    COALESCE(g.EnglishCountryRegionName, N'Unknown')                                 AS [Customer Country],
    c.CustomerKey                                                                    AS [Source Entity Key],
    c.CustomerAlternateKey                                                           AS [Source Business Key]
FROM AdventureWorksDW2025.dbo.DimCustomer AS c
LEFT JOIN AdventureWorksDW2025.dbo.DimGeography AS g ON g.GeographyKey = c.GeographyKey
UNION ALL
SELECT
    CAST(r.ResellerKey AS bigint) * 2 + 1,
    N'Reseller',
    CAST(r.ResellerName AS nvarchar(200)),
    COALESCE(r.BusinessType, N'Not applicable'),
    COALESCE(g.City, N'Unknown'),
    COALESCE(g.StateProvinceName, N'Unknown'),
    COALESCE(g.EnglishCountryRegionName, N'Unknown'),
    r.ResellerKey,
    r.ResellerAlternateKey
FROM AdventureWorksDW2025.dbo.DimReseller AS r
LEFT JOIN AdventureWorksDW2025.dbo.DimGeography AS g ON g.GeographyKey = r.GeographyKey;
GO
