/*
  20_performance_baseline.sql        STATUS: NOT EXECUTED (requires deployment)
  PURPOSE  PERF-01 SQL baseline: elapsed time, CPU time and logical reads per reporting view.
           Forces every column to be computed (CHECKSUM(*)) so the whole view is read.
  CONTEXT  AdventureWorks_Reporting. Read-only. No cache clearing (server-level) is performed:
           run three times and record the cold first run and the warm median.
  RUN      sqlcmd -S localhost -E -C -b -W -d AdventureWorks_Reporting -i sql/validation/20_performance_baseline.sql
  PERF-02  Capture actual execution plans in SSMS for the fact and customer views.
  RECORD   Results in docs/validation.md section 9 (date, run number, ms, reads).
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
SET STATISTICS TIME ON;
SET STATISTICS IO ON;

SELECT 'vw_Fact_Sales'        AS [View], COUNT_BIG(*) AS Rows_, CHECKSUM_AGG(CHECKSUM(*)) AS Fingerprint FROM reporting.vw_Fact_Sales;
SELECT 'vw_Dim_Customer'      AS [View], COUNT_BIG(*) AS Rows_, CHECKSUM_AGG(CHECKSUM(*)) AS Fingerprint FROM reporting.vw_Dim_Customer;
SELECT 'vw_Dim_Product'       AS [View], COUNT_BIG(*) AS Rows_, CHECKSUM_AGG(CHECKSUM(*)) AS Fingerprint FROM reporting.vw_Dim_Product;
SELECT 'vw_Dim_Date'          AS [View], COUNT_BIG(*) AS Rows_, CHECKSUM_AGG(CHECKSUM(*)) AS Fingerprint FROM reporting.vw_Dim_Date;
SELECT 'vw_Dim_SalesTerritory' AS [View], COUNT_BIG(*) AS Rows_, CHECKSUM_AGG(CHECKSUM(*)) AS Fingerprint FROM reporting.vw_Dim_SalesTerritory;
SELECT 'vw_Dim_SalesChannel'  AS [View], COUNT_BIG(*) AS Rows_, CHECKSUM_AGG(CHECKSUM(*)) AS Fingerprint FROM reporting.vw_Dim_SalesChannel;
SELECT 'vw_Param_AsOfDate'    AS [View], COUNT_BIG(*) AS Rows_, CHECKSUM_AGG(CHECKSUM(*)) AS Fingerprint FROM reporting.vw_Param_AsOfDate;

SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
GO
