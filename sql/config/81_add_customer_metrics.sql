/*
  81_add_customer_metrics.sql
  PURPOSE  Register the Customer Analytics flow metrics approved 2026-12-11 (Step 28), so Calc_Comparison and the
           comparability warnings apply to them once the measures exist in the model.
  CONTEXT  AdventureWorks_Reporting. Depends on 20_seed_config_data.sql and 50_add_metric_channel_scope.sql.
  CHANGES  Inserts five rows into config.MetricCatalog (all Internet scope, Customers folder):
             NEW_CUSTOMERS                  New Customers                 distinct consumers whose first observed order is in the window
             RETURNING_CUSTOMERS            Returning Customers           active consumers whose first observed order is before the window
             RETURNING_CUSTOMER_SHARE       Returning Customer Share %    Returning Customers / Active Consumers (percentage points)
             ORDERS_PER_ACTIVE_CUSTOMER     Orders per Active Customer    Internet Orders / Active Consumers
             NET_SALES_PER_ACTIVE_CUSTOMER  Net Sales per Active Customer Internet Net Sales / Active Consumers
           Counts favor an increase; the share and per-customer ratios are Neutral (they reflect mix and the
           acquisition volume). Internet only, so not displaced-posting affected. Composition sensitive: the Internet
           order composition change (from 2012-12-28) can affect all five.
           Point-in-time snapshot metrics (inactive customers, observed value to date) have no CY/PY and are not
           registered. No existing row, rule, event, coverage boundary or reporting cutoff is changed.
           Rows are inert until a model measure with the same name exists (lookups are by measure name).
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
    ('NEW_CUSTOMERS',                 N'New Customers',                 'Supporting', N'Customers', N'#,0',    'Increase', 'Absolute',         1, 130, 0, 1, 'Internet'),
    ('RETURNING_CUSTOMERS',           N'Returning Customers',           'Supporting', N'Customers', N'#,0',    'Increase', 'Absolute',         1, 140, 0, 1, 'Internet'),
    ('RETURNING_CUSTOMER_SHARE',      N'Returning Customer Share %',    'Supporting', N'Customers', N'0.0%',   'Neutral',  'PercentagePoints', 0, 150, 0, 1, 'Internet'),
    ('ORDERS_PER_ACTIVE_CUSTOMER',    N'Orders per Active Customer',    'Supporting', N'Customers', N'#,0.00', 'Neutral',  'Absolute',         1, 160, 0, 1, 'Internet'),
    ('NET_SALES_PER_ACTIVE_CUSTOMER', N'Net Sales per Active Customer', 'Supporting', N'Customers', N'#,0.00', 'Neutral',  'Absolute',         1, 170, 0, 1, 'Internet');

BEGIN TRANSACTION;

IF EXISTS (
    SELECT 1 FROM @Metric s
    JOIN config.MetricCatalog t ON t.MetricCode = s.MetricCode OR t.MeasureName = s.MeasureName
    WHERE EXISTS (SELECT s.MetricCode, s.MeasureName, s.MetricRole, s.DisplayFolder, s.FormatString, s.FavorableDirection, s.VarianceUnit,
                         s.SupportsRelativeVariance, s.SortOrder, s.IsDisplacedPostingAffected, s.IsCompositionSensitive, s.MetricChannelScope, CAST('Approved' AS varchar(20))
                  EXCEPT
                  SELECT t.MetricCode, t.MeasureName, t.MetricRole, t.DisplayFolder, t.FormatString, t.FavorableDirection, t.VarianceUnit,
                         t.SupportsRelativeVariance, t.SortOrder, t.IsDisplacedPostingAffected, t.IsCompositionSensitive, t.MetricChannelScope, t.ApprovalStatus))
    THROW 50081, N'CONFLICT: config.MetricCatalog already holds a different row for a customer metric. Nothing was changed.', 1;

INSERT INTO config.MetricCatalog
    (MetricCode, MeasureName, MetricRole, DisplayFolder, FormatString, FavorableDirection, VarianceUnit, SupportsRelativeVariance,
     SortOrder, IsDisplacedPostingAffected, IsCompositionSensitive, MetricChannelScope, ApprovalStatus, Notes)
SELECT s.MetricCode, s.MeasureName, s.MetricRole, s.DisplayFolder, s.FormatString, s.FavorableDirection, s.VarianceUnit, s.SupportsRelativeVariance,
       s.SortOrder, s.IsDisplacedPostingAffected, s.IsCompositionSensitive, s.MetricChannelScope, 'Approved',
       N'Approved 2026-12-11 for Customer Analytics (Step 28). First observed purchase basis; not confirmed acquisition.'
FROM @Metric s
WHERE NOT EXISTS (SELECT 1 FROM config.MetricCatalog t WHERE t.MetricCode = s.MetricCode);

DECLARE @Inserted int = @@ROWCOUNT;
COMMIT TRANSACTION;

PRINT CONCAT('81_add_customer_metrics: metrics inserted ', @Inserted);
GO
