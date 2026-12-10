/*
  30_migrate_comparability_config.sql
  PURPOSE  Apply the comparability configuration approved 2026-12-09:
             1. Accepted analytical coverage boundaries per channel (not verified source completeness).
             2. OUTSIDE_COVERAGE rules for Reseller and Internet, approved and active.
             3. DISPLACED_POSTING rule, approved and active.
             4. MetricCatalog.IsDisplacedPostingAffected, validated per metric (1 = the metric can be affected).
  CONTEXT  AdventureWorks_Reporting. Depends on 20_seed_config_data.sql. Runs on a fresh deployment
           (after the seed) and upgrades an existing one; both reach the same configuration.
  SAFETY   All-or-nothing transaction. Re-running changes nothing. Every target must be in its seeded
           state or already in the approved state, otherwise the script fails and changes nothing.
           No DELETE or DROP. Does not touch the reporting cutoff, source events or source databases.
  HISTORY  The pending coverage placeholder rows are kept (inactive); approved rows are added beside them.
           Updated rules record their previous status in Notes.
  EVIDENCE docs/validation.md section 9.4.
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

DECLARE @Coverage TABLE (SalesChannel varchar(10), StartDate date, EndDate date, Basis nvarchar(500));
INSERT @Coverage VALUES
    ('Internet', '20110101', '20131231', N'Accepted analytical coverage, approved 2026-12-09; not verified source completeness. Starts at the first full month. December 2013 has Internet orders on all 31 days; January 2014 has no bike sales. docs/validation.md section 9.4.'),
    ('Reseller', '20110101', '20131130', N'Accepted analytical coverage, approved 2026-12-09; not verified source completeness. Starts at the first full month. Ends at the month-end of the last recorded posting (2013-11-29). docs/validation.md section 9.4.');

-- Rules that exist in the seed and change state
DECLARE @Rule TABLE (RuleCode varchar(40), SeedStatus varchar(20), SeedNotes nvarchar(500), ApprovedNotes nvarchar(500));
INSERT @Rule VALUES
    ('DISPLACED_POSTING', 'PendingValidation',
     N'Inactive until each KPI is validated (CMP-02), the affected-KPI criterion is approved and MetricCatalog flags are set.',
     N'Approved 2026-12-09 (previously PendingValidation, inactive). Criterion: any genuine change, excluding rounding. The metric flag means "can be affected"; whether a comparison is affected depends on its filter context.'),
    ('OUTSIDE_COVERAGE', 'PendingApproval',
     N'Inactive until coverage boundaries are validated and approved. Channel scope applies per channel when activated; add an Internet row then.',
     N'Approved 2026-12-09 (previously PendingApproval, inactive). Reseller scope. Bounds are in config.CoverageBoundary: accepted analytical coverage, not verified completeness.');

DECLARE @InternetNotes nvarchar(500) = N'Added and approved 2026-12-09. Internet scope. Bounds are in config.CoverageBoundary: accepted analytical coverage, not verified completeness.';

DECLARE @Flag TABLE (MetricCode varchar(30), Flag bit);
INSERT @Flag VALUES
    ('NET_SALES', 1), ('GROSS_PROFIT', 1), ('GROSS_MARGIN_PCT', 1), ('ORDERS', 1), ('UNITS_SOLD', 1), ('ACTIVE_CUSTOMERS', 1),
    ('STANDARD_PRODUCT_COST', 1), ('ACTIVE_RESELLERS', 1), ('ACTIVE_CONSUMERS', 0);

-- ===== Preconditions (nothing is changed if any fails)
IF EXISTS (SELECT 1 FROM config.CoverageBoundary t JOIN @Coverage c ON c.SalesChannel = t.SalesChannel
           WHERE t.IsActive = 1 AND (t.CoverageStartDate <> c.StartDate OR t.CoverageEndDate <> c.EndDate OR t.Basis IS NULL OR t.Basis <> c.Basis))
    THROW 50001, N'CONFLICT: an active coverage boundary differs from the approved values. Nothing was changed.', 1;

IF EXISTS (SELECT 1 FROM @Rule r
           WHERE NOT EXISTS (SELECT 1 FROM config.ComparisonRule t
                             WHERE t.RuleCode = r.RuleCode
                               AND (   (t.ApprovalStatus = r.SeedStatus AND t.IsActive = 0 AND t.Notes = r.SeedNotes)
                                    OR (t.ApprovalStatus = 'Approved'   AND t.IsActive = 1 AND t.Notes = r.ApprovedNotes))))
    THROW 50002, N'CONFLICT: DISPLACED_POSTING or OUTSIDE_COVERAGE is missing or in an unexpected state. Nothing was changed.', 1;

IF EXISTS (SELECT 1 FROM config.ComparisonRule
           WHERE RuleCode = 'OUTSIDE_COVERAGE_INTERNET'
             AND NOT (TestType = 'Coverage' AND ChannelScope = 'Internet' AND ApprovalStatus = 'Approved' AND IsActive = 1 AND Notes = @InternetNotes))
    THROW 50003, N'CONFLICT: OUTSIDE_COVERAGE_INTERNET exists with different values. Nothing was changed.', 1;

IF EXISTS (SELECT 1 FROM @Flag f LEFT JOIN config.MetricCatalog t ON t.MetricCode = f.MetricCode
           WHERE t.MetricCode IS NULL OR t.IsDisplacedPostingAffected <> f.Flag)
    THROW 50004, N'CONFLICT: a metric is missing or already has a different IsDisplacedPostingAffected value. Nothing was changed.', 1;

-- ===== Apply
DECLARE @CoverageAdded int, @RulesUpdated int, @RulesAdded int, @FlagsSet int;

BEGIN TRANSACTION;

INSERT INTO config.CoverageBoundary (SalesChannel, CoverageStartDate, CoverageEndDate, Basis, ValidationStatus, IsActive)
SELECT c.SalesChannel, c.StartDate, c.EndDate, c.Basis, 'Approved', 1
FROM @Coverage c
WHERE NOT EXISTS (SELECT 1 FROM config.CoverageBoundary t WHERE t.SalesChannel = c.SalesChannel AND t.IsActive = 1);
SET @CoverageAdded = @@ROWCOUNT;

UPDATE t SET ApprovalStatus = 'Approved', IsActive = 1, Notes = r.ApprovedNotes
FROM config.ComparisonRule t JOIN @Rule r ON r.RuleCode = t.RuleCode
WHERE t.IsActive = 0;
SET @RulesUpdated = @@ROWCOUNT;

INSERT INTO config.ComparisonRule (RuleCode, RuleName, TestType, ChannelScope, PeriodScope, CalendarTypeScope, MetricScope, MetricFlag, Action, Message, Precedence, ApprovalStatus, IsActive, Notes)
SELECT 'OUTSIDE_COVERAGE_INTERNET', N'Outside established historical coverage (Internet)', t.TestType, 'Internet', t.PeriodScope, t.CalendarTypeScope, t.MetricScope, t.MetricFlag, t.Action, t.Message, 31, 'Approved', 1, @InternetNotes
FROM config.ComparisonRule t
WHERE t.RuleCode = 'OUTSIDE_COVERAGE'
  AND NOT EXISTS (SELECT 1 FROM config.ComparisonRule x WHERE x.RuleCode = 'OUTSIDE_COVERAGE_INTERNET');
SET @RulesAdded = @@ROWCOUNT;

UPDATE t SET IsDisplacedPostingAffected = f.Flag
FROM config.MetricCatalog t JOIN @Flag f ON f.MetricCode = t.MetricCode
WHERE t.IsDisplacedPostingAffected IS NULL;
SET @FlagsSet = @@ROWCOUNT;

COMMIT TRANSACTION;

PRINT CONCAT('30_migrate_comparability_config: coverage rows added ', @CoverageAdded, ', rules updated ', @RulesUpdated,
             ', rules added ', @RulesAdded, ', metric flags set ', @FlagsSet);
GO
