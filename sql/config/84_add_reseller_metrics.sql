/*
  84_add_reseller_metrics.sql
  PURPOSE  Register the Reseller & Sales Force flow and quota metrics approved 2026-12-12 (Step 29.2), so
           Calc_Comparison and the comparability warnings apply to them once the measures exist in the model.
  CONTEXT  AdventureWorks_Reporting. Depends on 20_seed_config_data.sql and 50_add_metric_channel_scope.sql.
  CHANGES  Inserts seven rows into config.MetricCatalog, all Reseller scope:
             NEW_ACCOUNTS          New Accounts          resellers whose first observed order is in the window
             RETURNING_ACCOUNTS    Returning Accounts    active resellers first observed before the window
             REACTIVATED_ACCOUNTS  Reactivated Accounts  returning resellers whose first order in the window ends a
                                                         gap of more than 6 months
             SALES_QUOTA           Sales Quota           quota of the complete quota quarters in the window
             QUOTA_ELIGIBLE_SALES  Quota-Eligible Sales  Net Sales of the employee-quarters that have that quota
             QUOTA_ATTAINMENT      Quota Attainment %    Quota-Eligible Sales / Sales Quota
             QUOTA_VARIANCE        Quota Variance        Quota-Eligible Sales - Sales Quota
           Displaced reseller postings can move sales or first orders across a window boundary, so every metric except
           Sales Quota is flagged. None is composition sensitive (that rule describes Internet orders only).
           No existing row, rule, event, coverage boundary or reporting cutoff is changed. Rows are inert until a model
           measure with the same name exists (lookups are by measure name).
  SAFETY   All-or-nothing transaction. Re-running changes nothing. An existing row with one of these codes or names
           that differs makes the script fail without changes. No UPDATE, DELETE or DROP.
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
    ('NEW_ACCOUNTS',         N'New Accounts',         'Supporting', N'Accounts', N'#,0',  'Increase', 'Absolute',         1, 180, 1, 0, 'Reseller'),
    ('RETURNING_ACCOUNTS',   N'Returning Accounts',   'Supporting', N'Accounts', N'#,0',  'Increase', 'Absolute',         1, 190, 1, 0, 'Reseller'),
    ('REACTIVATED_ACCOUNTS', N'Reactivated Accounts', 'Supporting', N'Accounts', N'#,0',  'Neutral',  'Absolute',         1, 200, 1, 0, 'Reseller'),
    ('SALES_QUOTA',          N'Sales Quota',          'Supporting', N'Quota',    N'#,0',  'Neutral',  'Absolute',         1, 210, 0, 0, 'Reseller'),
    ('QUOTA_ELIGIBLE_SALES', N'Quota-Eligible Sales', 'Supporting', N'Quota',    N'#,0',  'Increase', 'Absolute',         1, 220, 1, 0, 'Reseller'),
    ('QUOTA_ATTAINMENT',     N'Quota Attainment %',   'Supporting', N'Quota',    N'0.0%', 'Increase', 'PercentagePoints', 0, 230, 1, 0, 'Reseller'),
    ('QUOTA_VARIANCE',       N'Quota Variance',       'Supporting', N'Quota',    N'#,0',  'Increase', 'Absolute',         0, 240, 1, 0, 'Reseller');

BEGIN TRANSACTION;

IF EXISTS (
    SELECT 1 FROM @Metric s
    JOIN config.MetricCatalog t ON t.MetricCode = s.MetricCode OR t.MeasureName = s.MeasureName
    WHERE EXISTS (SELECT s.MetricCode, s.MeasureName, s.MetricRole, s.DisplayFolder, s.FormatString, s.FavorableDirection, s.VarianceUnit,
                         s.SupportsRelativeVariance, s.SortOrder, s.IsDisplacedPostingAffected, s.IsCompositionSensitive, s.MetricChannelScope, CAST('Approved' AS varchar(20))
                  EXCEPT
                  SELECT t.MetricCode, t.MeasureName, t.MetricRole, t.DisplayFolder, t.FormatString, t.FavorableDirection, t.VarianceUnit,
                         t.SupportsRelativeVariance, t.SortOrder, t.IsDisplacedPostingAffected, t.IsCompositionSensitive, t.MetricChannelScope, t.ApprovalStatus))
    THROW 50091, N'CONFLICT: config.MetricCatalog already holds a different row for a reseller metric. Nothing was changed.', 1;

INSERT INTO config.MetricCatalog
    (MetricCode, MeasureName, MetricRole, DisplayFolder, FormatString, FavorableDirection, VarianceUnit, SupportsRelativeVariance,
     SortOrder, IsDisplacedPostingAffected, IsCompositionSensitive, MetricChannelScope, ApprovalStatus, Notes)
SELECT s.MetricCode, s.MeasureName, s.MetricRole, s.DisplayFolder, s.FormatString, s.FavorableDirection, s.VarianceUnit, s.SupportsRelativeVariance,
       s.SortOrder, s.IsDisplacedPostingAffected, s.IsCompositionSensitive, s.MetricChannelScope, 'Approved',
       N'Approved 2026-12-12 for Reseller & Sales Force Analytics (Step 29.2). First observed order basis; not confirmed acquisition.'
FROM @Metric s
WHERE NOT EXISTS (SELECT 1 FROM config.MetricCatalog t WHERE t.MetricCode = s.MetricCode);

DECLARE @Inserted int = @@ROWCOUNT;
COMMIT TRANSACTION;

PRINT CONCAT('84_add_reseller_metrics: metrics inserted ', @Inserted);
GO
