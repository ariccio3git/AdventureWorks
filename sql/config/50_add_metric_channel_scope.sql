/*
  50_add_metric_channel_scope.sql
  PURPOSE  Record the inherent sales-channel scope of each metric, so a comparability warning is shown
           only when its channel can contribute to the metric (stakeholder requirement, 2026-12-09).
           A warning applies when its channel is in the report's channel selection AND the metric's
           scope is 'All' or that channel.
  CONTEXT  AdventureWorks_Reporting. Depends on 20_seed_config_data.sql.
  CHANGES  config.MetricCatalog gains MetricChannelScope ('All', 'Internet' or 'Reseller'; default 'All').
           ACTIVE_CONSUMERS -> Internet, ACTIVE_RESELLERS -> Reseller. Every other metric stays 'All'.
           No value, rule, event, coverage boundary or reporting cutoff is changed.
  SAFETY   All-or-nothing transaction. Re-running changes nothing. A scope that is neither the default
           nor the approved value makes the script fail without changes. No DELETE or DROP.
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
SET NOCOUNT ON;
SET XACT_ABORT ON;

-- ===== Preconditions
IF (SELECT COUNT(*) FROM config.MetricCatalog WHERE MetricCode IN ('ACTIVE_CONSUMERS', 'ACTIVE_RESELLERS')) <> 2
    THROW 50021, N'CONFLICT: a metric to be scoped is missing. Nothing was changed.', 1;

-- ===== Apply
-- Statements that name the new column run as dynamic SQL because it does not exist when this batch compiles.
DECLARE @ColumnAdded int = 0, @MetricsScoped int = 0;

BEGIN TRANSACTION;

IF COL_LENGTH(N'config.MetricCatalog', N'MetricChannelScope') IS NULL
BEGIN
    EXEC (N'ALTER TABLE config.MetricCatalog ADD MetricChannelScope varchar(10) NOT NULL
              CONSTRAINT DF_MetricCatalog_ChannelScope DEFAULT ''All''
              CONSTRAINT CK_MetricCatalog_ChannelScope CHECK (MetricChannelScope IN (''All'', ''Internet'', ''Reseller''));');
    SET @ColumnAdded = 1;
END;

EXEC sys.sp_executesql N'
    IF EXISTS (SELECT 1 FROM config.MetricCatalog
               WHERE NOT (   MetricChannelScope = ''All''
                          OR (MetricCode = ''ACTIVE_CONSUMERS'' AND MetricChannelScope = ''Internet'')
                          OR (MetricCode = ''ACTIVE_RESELLERS'' AND MetricChannelScope = ''Reseller'')))
        THROW 50022, N''CONFLICT: a metric has an unexpected channel scope. Nothing was changed.'', 1;

    UPDATE config.MetricCatalog
    SET MetricChannelScope = CASE MetricCode WHEN ''ACTIVE_CONSUMERS'' THEN ''Internet'' ELSE ''Reseller'' END
    WHERE MetricCode IN (''ACTIVE_CONSUMERS'', ''ACTIVE_RESELLERS'') AND MetricChannelScope = ''All'';
    SET @n = @@ROWCOUNT;',
    N'@n int OUTPUT', @n = @MetricsScoped OUTPUT;

COMMIT TRANSACTION;

PRINT CONCAT('50_add_metric_channel_scope: column added ', @ColumnAdded, ', metrics scoped ', @MetricsScoped);
GO
