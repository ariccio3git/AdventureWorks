/*
  60_add_product_metrics.sql
  PURPOSE  Register the two per-unit metrics approved for the Product Performance page (2026-12-10),
           so Calc_Comparison and the comparability warnings apply to them.
  CONTEXT  AdventureWorks_Reporting. Depends on 20_seed_config_data.sql and 50_add_metric_channel_scope.sql.
  CHANGES  Inserts two rows into config.MetricCatalog:
             AVERAGE_SELLING_PRICE  Average Selling Price  = Net Sales / Units Sold
             GROSS_PROFIT_PER_UNIT  Gross Profit per Unit  = Gross Profit / Units Sold
           Both: two-decimal format, increase is favorable, absolute and relative variance, channel scope All,
           displaced-posting affected (ratios of affected amounts) and composition sensitive
           (metrics.md section 8: supporting ratio metrics once approved).
           No existing row, rule, event, coverage boundary or reporting cutoff is changed.
  SAFETY   All-or-nothing transaction. Re-running changes nothing. An existing row with one of these codes or
           names that differs makes the script fail without changes. No UPDATE, DELETE or DROP.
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
    ('AVERAGE_SELLING_PRICE', N'Average Selling Price', 'Supporting', N'Sales',         N'#,0.00', 'Increase', 'Absolute', 1, 100, 1, 1, 'All'),
    ('GROSS_PROFIT_PER_UNIT', N'Gross Profit per Unit', 'Supporting', N'Profitability', N'#,0.00', 'Increase', 'Absolute', 1, 110, 1, 1, 'All');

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
    THROW 50031, N'CONFLICT: config.MetricCatalog already holds a different row for a product metric. Nothing was changed.', 1;

INSERT INTO config.MetricCatalog
    (MetricCode, MeasureName, MetricRole, DisplayFolder, FormatString, FavorableDirection, VarianceUnit, SupportsRelativeVariance,
     SortOrder, IsDisplacedPostingAffected, IsCompositionSensitive, MetricChannelScope, ApprovalStatus, Notes)
SELECT s.MetricCode, s.MeasureName, s.MetricRole, s.DisplayFolder, s.FormatString, s.FavorableDirection, s.VarianceUnit, s.SupportsRelativeVariance,
       s.SortOrder, s.IsDisplacedPostingAffected, s.IsCompositionSensitive, s.MetricChannelScope, 'Approved',
       N'Approved 2026-12-10 for Product Performance. Ratio of aggregated amounts.'
FROM @Metric s
WHERE NOT EXISTS (SELECT 1 FROM config.MetricCatalog t WHERE t.MetricCode = s.MetricCode);

DECLARE @Inserted int = @@ROWCOUNT;
COMMIT TRANSACTION;

PRINT CONCAT('60_add_product_metrics: metrics inserted ', @Inserted);
GO
