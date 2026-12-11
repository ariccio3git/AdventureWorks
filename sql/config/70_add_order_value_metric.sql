/*
  70_add_order_value_metric.sql
  PURPOSE  Register the metric approved for the Channel & Territory Performance page (2026-12-11),
           so Calc_Comparison and the comparability warnings apply to it.
  CONTEXT  AdventureWorks_Reporting. Depends on 20_seed_config_data.sql and 50_add_metric_channel_scope.sql.
  CHANGES  Inserts one row into config.MetricCatalog:
             AVERAGE_ORDER_VALUE  Average Order Value  = Net Sales / Orders
           Supporting metric, two-decimal format, favorable direction Neutral (a higher order value is not
           inherently better: it reflects order composition and channel mix), absolute and relative variance,
           channel scope All, displaced-posting affected and composition sensitive (it inherits the Orders
           warnings, metrics.md section 8).
           No existing row, rule, event, coverage boundary or reporting cutoff is changed.
  SAFETY   All-or-nothing transaction. Re-running changes nothing. An existing row with this code or name that
           differs makes the script fail without changes. No UPDATE, DELETE or DROP.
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

DECLARE @Metric TABLE
(
    MetricCode varchar(30), MeasureName nvarchar(60), MetricRole varchar(15), DisplayFolder nvarchar(50),
    FormatString nvarchar(50), FavorableDirection varchar(10), VarianceUnit varchar(20),
    SupportsRelativeVariance bit, SortOrder int, IsDisplacedPostingAffected bit, IsCompositionSensitive bit,
    MetricChannelScope varchar(10)
);
INSERT INTO @Metric VALUES
    ('AVERAGE_ORDER_VALUE', N'Average Order Value', 'Supporting', N'Sales', N'#,0.00', 'Neutral', 'Absolute', 1, 120, 1, 1, 'All');

BEGIN TRANSACTION;

-- A row that shares a code or a name must match in every value.
IF EXISTS (
    SELECT 1 FROM @Metric s
    JOIN config.MetricCatalog t ON t.MetricCode = s.MetricCode OR t.MeasureName = s.MeasureName
    WHERE EXISTS (SELECT s.MetricCode, s.MeasureName, s.MetricRole, s.DisplayFolder, s.FormatString, s.FavorableDirection, s.VarianceUnit,
                         s.SupportsRelativeVariance, s.SortOrder, s.IsDisplacedPostingAffected, s.IsCompositionSensitive, s.MetricChannelScope, CAST('Approved' AS varchar(20))
                  EXCEPT
                  SELECT t.MetricCode, t.MeasureName, t.MetricRole, t.DisplayFolder, t.FormatString, t.FavorableDirection, t.VarianceUnit,
                         t.SupportsRelativeVariance, t.SortOrder, t.IsDisplacedPostingAffected, t.IsCompositionSensitive, t.MetricChannelScope, t.ApprovalStatus))
    THROW 50032, N'CONFLICT: config.MetricCatalog already holds a different row for Average Order Value. Nothing was changed.', 1;

INSERT INTO config.MetricCatalog
    (MetricCode, MeasureName, MetricRole, DisplayFolder, FormatString, FavorableDirection, VarianceUnit, SupportsRelativeVariance,
     SortOrder, IsDisplacedPostingAffected, IsCompositionSensitive, MetricChannelScope, ApprovalStatus, Notes)
SELECT s.MetricCode, s.MeasureName, s.MetricRole, s.DisplayFolder, s.FormatString, s.FavorableDirection, s.VarianceUnit, s.SupportsRelativeVariance,
       s.SortOrder, s.IsDisplacedPostingAffected, s.IsCompositionSensitive, s.MetricChannelScope, 'Approved',
       N'Approved 2026-12-11 for Channel & Territory Performance. Ratio of aggregated amounts; neutral variance color.'
FROM @Metric s
WHERE NOT EXISTS (SELECT 1 FROM config.MetricCatalog t WHERE t.MetricCode = s.MetricCode);

DECLARE @Inserted int = @@ROWCOUNT;
COMMIT TRANSACTION;

PRINT CONCAT('70_add_order_value_metric: metrics inserted ', @Inserted);
GO
