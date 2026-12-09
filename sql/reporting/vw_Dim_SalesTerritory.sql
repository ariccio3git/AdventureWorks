/*
  vw_Dim_SalesTerritory.sql
  Sales territory dimension. Source key preserved. Key 11 (region 'NA') is excluded: approved decision, it has no sales in either fact (verified in sql/validation/01_source_validation.sql; re-verified by KEY-04 on every deployment).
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
CREATE OR ALTER VIEW reporting.vw_Dim_SalesTerritory
AS
SELECT
    t.SalesTerritoryKey      AS [Sales Territory Key],
    t.SalesTerritoryRegion   AS [Sales Territory Region],
    t.SalesTerritoryCountry  AS [Sales Territory Country],
    t.SalesTerritoryGroup    AS [Sales Territory Group]
FROM AdventureWorksDW2025.dbo.DimSalesTerritory AS t
WHERE t.SalesTerritoryKey <> 11;
GO
