/*
  02_create_schemas.sql
  PURPOSE  1) Stop if AdventureWorks_Reporting already holds user objects that this deployment does not own.
           2) Create schemas [reporting] and [config] if absent. No drops.
  CONTEXT  AdventureWorks_Reporting (the script switches to it and verifies).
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
-- Unexpected-object guard: any user table/view/routine/etc. outside the planned inventory is a conflict.
IF EXISTS (
    SELECT 1
    FROM sys.objects AS o JOIN sys.schemas AS s ON s.schema_id = o.schema_id
    WHERE o.is_ms_shipped = 0
      AND o.type IN ('U', 'V', 'P', 'FN', 'IF', 'TF', 'TR', 'SO', 'SN', 'AF', 'FS', 'FT')
      AND CONCAT(s.name, N'.', o.name) NOT IN (
          N'config.ReportingCutoff', N'config.DateSelectionProfile', N'config.CoverageBoundary', N'config.SourceDataEvent',
          N'config.ComparisonRule', N'config.MetricCatalog', N'config.CustomerThreshold', N'config.ComparisonRuleMetric', N'config.ComparisonRuleCondition', N'config.ResellerAccountThreshold',
          N'reporting.vw_Dim_Date', N'reporting.vw_Dim_Product', N'reporting.vw_Dim_SalesChannel', N'reporting.vw_Dim_SalesTerritory',
          N'reporting.vw_Dim_Customer', N'reporting.vw_Fact_Sales', N'reporting.vw_Param_AsOfDate',
          N'reporting.vw_Dim_Order', N'reporting.vw_Fact_CustomerSnapshot',
          N'reporting.vw_Dim_Employee', N'reporting.vw_Fact_SalesQuota', N'reporting.vw_Fact_ResellerSnapshot'))
BEGIN
    RAISERROR(N'CONFLICT: AdventureWorks_Reporting contains user objects outside the planned inventory. Nothing was changed. Run 00_preflight_inventory.sql and review.', 16, 1);
    SET NOEXEC ON;
END
GO
IF SCHEMA_ID(N'reporting') IS NULL EXEC (N'CREATE SCHEMA [reporting] AUTHORIZATION [dbo]');
IF SCHEMA_ID(N'config')    IS NULL EXEC (N'CREATE SCHEMA [config] AUTHORIZATION [dbo]');
GO
