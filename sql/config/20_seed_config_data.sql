/*
  20_seed_config_data.sql
  PURPOSE  Insert approved seed rows. Insert-only (no UPDATE, DELETE or MERGE), and CONFLICT-DETECTING:
           for every table the seed rows are staged in a session temp table; if a row with the same
           natural key already exists with ANY different value (or an active cutoff differs), the script
           raises an error and stops (SET NOEXEC ON) instead of silently ignoring or overwriting it.
           Re-running against an identical deployment inserts nothing and succeeds.
  CONTEXT  AdventureWorks_Reporting. Depends on 10_create_config_tables.sql.
  NOTE     This is the INITIAL seed. Approved changes are separate reviewed migration scripts, run after
           it. Rows and columns owned by the migrations (30, 40) are exempt from the conflict check here
           (those scripts verify them), so the seed stays re-runnable after migration. Other changes
           (for example a new cutoff) still report a conflict by design.
  SCOPE    Seeds the ORIGINAL policy: coverage boundaries as pending placeholders, the displaced-posting
           and coverage rules inactive, and suppression actions. 30 activates the approved boundaries and
           rules; 40 changes suppression to warnings.
  SOURCE   docs/metrics.md, docs/architecture.md, docs/data-discovery.md section 11.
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

-- ===== 1. Reporting cutoff 2013-11-30 (approved reporting policy, not inferred from data).
-- ApprovedDate 2026-12-08 = date the policy was committed to docs/metrics.md (commit 72814c2); approved by stakeholder.
SELECT CAST('20131130' AS date) AS CutoffDate, CAST('Approved' AS varchar(20)) AS ApprovalStatus, CAST('20261208' AS date) AS ApprovedDate,
       CAST(N'docs/metrics.md section 4 (commit 72814c2)' AS nvarchar(200)) AS ApprovalReference,
       CAST(N'Latest month-end covered by both channels (December 2013 has no reseller sales; January 2014 has no bike sales). An approved reporting boundary, not proof of source completeness.' AS nvarchar(1000)) AS Rationale,
       CAST(1 AS bit) AS IsActive
INTO #Seed_Cutoff;
GO
IF EXISTS (SELECT 1 FROM config.ReportingCutoff c WHERE c.IsActive = 1 AND c.CutoffDate NOT IN (SELECT CutoffDate FROM #Seed_Cutoff))
   OR EXISTS (SELECT 1 FROM #Seed_Cutoff s JOIN config.ReportingCutoff t ON t.CutoffDate = s.CutoffDate
              WHERE EXISTS (SELECT s.ApprovalStatus, s.ApprovedDate, s.ApprovalReference, s.Rationale, s.IsActive EXCEPT SELECT t.ApprovalStatus, t.ApprovedDate, t.ApprovalReference, t.Rationale, t.IsActive))
BEGIN
    RAISERROR(N'CONFLICT: config.ReportingCutoff already holds a different active cutoff or a different row for the seed date. Nothing was changed. Review before continuing.', 16, 1);
    SET NOEXEC ON;
END
GO
INSERT INTO config.ReportingCutoff (CutoffDate, ApprovalStatus, ApprovedDate, ApprovalReference, Rationale, IsActive)
SELECT s.CutoffDate, s.ApprovalStatus, s.ApprovedDate, s.ApprovalReference, s.Rationale, s.IsActive
FROM #Seed_Cutoff s WHERE NOT EXISTS (SELECT 1 FROM config.ReportingCutoff t WHERE t.CutoffDate = s.CutoffDate);
GO

-- ===== 2. Date-selection profiles. Reseller and Internet earliest dates are deferred to those report designs.
SELECT * INTO #Seed_Profile FROM (VALUES
    (CAST('ExecutiveOverview' AS varchar(30)), CAST(N'Executive Overview' AS nvarchar(100)),                 CAST('MonthEnd' AS varchar(10)), CAST('20121231' AS date), CAST(0 AS bit), CAST('Approved' AS varchar(20)), CAST(N'docs/metrics.md section 4' AS nvarchar(500))),
    ('ResellerSales', N'Reseller Sales Performance (future)', 'MonthEnd', CAST(NULL AS date), CAST(0 AS bit), 'Deferred', N'Earliest selectable date deferred to report design.'),
    ('InternetSales', N'Internet Sales Performance (future)', 'Day',      CAST(NULL AS date), CAST(1 AS bit), 'Deferred', N'Earliest selectable date deferred to report design.')
) AS v (ProfileCode, ReportName, SelectionGranularity, EarliestSelectableDate, AllowsPartialMonths, ApprovalStatus, Notes);
GO
IF EXISTS (SELECT 1 FROM #Seed_Profile s JOIN config.DateSelectionProfile t ON t.ProfileCode = s.ProfileCode
           WHERE EXISTS (SELECT s.ReportName, s.SelectionGranularity, s.EarliestSelectableDate, s.AllowsPartialMonths, s.ApprovalStatus, s.Notes EXCEPT SELECT t.ReportName, t.SelectionGranularity, t.EarliestSelectableDate, t.AllowsPartialMonths, t.ApprovalStatus, t.Notes))
BEGIN
    RAISERROR(N'CONFLICT: config.DateSelectionProfile already holds a different row for a seed ProfileCode. Nothing was changed.', 16, 1);
    SET NOEXEC ON;
END
GO
INSERT INTO config.DateSelectionProfile (ProfileCode, ReportName, SelectionGranularity, EarliestSelectableDate, AllowsPartialMonths, ApprovalStatus, Notes)
SELECT s.ProfileCode, s.ReportName, s.SelectionGranularity, s.EarliestSelectableDate, s.AllowsPartialMonths, s.ApprovalStatus, s.Notes
FROM #Seed_Profile s WHERE NOT EXISTS (SELECT 1 FROM config.DateSelectionProfile t WHERE t.ProfileCode = s.ProfileCode);
GO

-- ===== 3. Coverage boundaries: placeholders only. Dates NULL, rows inactive: nothing invented, nothing can suppress a variance.
SELECT * INTO #Seed_Coverage FROM (VALUES
    (CAST('Internet' AS varchar(10)), CAST(NULL AS date), CAST(NULL AS date), CAST(N'Established coverage boundary not yet validated or approved (docs/metrics.md section 8, Open).' AS nvarchar(500)), CAST('PendingValidation' AS varchar(30)), CAST(0 AS bit)),
    ('Reseller', CAST(NULL AS date), CAST(NULL AS date), N'Established coverage boundary not yet validated or approved (docs/metrics.md section 8, Open).', 'PendingValidation', CAST(0 AS bit))
) AS v (SalesChannel, CoverageStartDate, CoverageEndDate, Basis, ValidationStatus, IsActive);
GO
-- The seeded placeholder must still be present unchanged; later approved rows may sit beside it.
IF EXISTS (SELECT 1 FROM #Seed_Coverage s
           WHERE EXISTS (SELECT 1 FROM config.CoverageBoundary t WHERE t.SalesChannel = s.SalesChannel)
             AND NOT EXISTS (SELECT 1 FROM config.CoverageBoundary t WHERE t.SalesChannel = s.SalesChannel
                             AND NOT EXISTS (SELECT s.CoverageStartDate, s.CoverageEndDate, s.Basis, s.ValidationStatus, s.IsActive EXCEPT SELECT t.CoverageStartDate, t.CoverageEndDate, t.Basis, t.ValidationStatus, t.IsActive)))
BEGIN
    RAISERROR(N'CONFLICT: config.CoverageBoundary already holds a different row for a seed channel. Nothing was changed.', 16, 1);
    SET NOEXEC ON;
END
GO
INSERT INTO config.CoverageBoundary (SalesChannel, CoverageStartDate, CoverageEndDate, Basis, ValidationStatus, IsActive)
SELECT s.SalesChannel, s.CoverageStartDate, s.CoverageEndDate, s.Basis, s.ValidationStatus, s.IsActive
FROM #Seed_Coverage s WHERE NOT EXISTS (SELECT 1 FROM config.CoverageBoundary t WHERE t.SalesChannel = s.SalesChannel);
GO

-- ===== 4. Source data events (qualified metadata; source transaction dates are never altered).
SELECT * INTO #Seed_Event FROM (VALUES
    (CAST('DISPLACED_2011_03_01' AS varchar(40)), CAST('DisplacedPosting' AS varchar(30)), CAST('Reseller' AS varchar(10)), CAST('20110301' AS date), CAST('20110201' AS date), CAST(NULL AS date), CAST(N'Reseller postings recorded on this date are suspected to belong to the stated earlier month. Suspected, not established; recorded date preserved.' AS nvarchar(1000)), CAST(N'docs/data-discovery.md section 11.6' AS nvarchar(200)), CAST('Suspected' AS varchar(30))),
    ('DISPLACED_2011_05_01', 'DisplacedPosting', 'Reseller', '20110501', '20110401', NULL, N'Reseller postings recorded on this date are suspected to belong to the stated earlier month. Suspected, not established; recorded date preserved.', N'docs/data-discovery.md section 11.6', 'Suspected'),
    ('DISPLACED_2011_07_01', 'DisplacedPosting', 'Reseller', '20110701', '20110601', NULL, N'Reseller postings recorded on this date are suspected to belong to the stated earlier month. Suspected, not established; recorded date preserved.', N'docs/data-discovery.md section 11.6', 'Suspected'),
    ('DISPLACED_2011_08_01', 'DisplacedPosting', 'Reseller', '20110801', '20110701', NULL, N'Reseller postings recorded on this date are suspected to belong to the stated earlier month. Suspected, not established; recorded date preserved.', N'docs/data-discovery.md section 11.6', 'Suspected'),
    ('INTERNET_COMPOSITION_2012_12_28', 'CompositionChange', 'Internet', NULL, NULL, '20121228', N'Recorded Internet order composition changed beginning on this date. The operational cause is not established.', N'docs/data-discovery.md section 11.2', 'ObservedCauseUnverified')
) AS v (EventCode, EventType, SalesChannel, RecordedDate, SuspectedAttributableMonth, EffectiveDate, Description, EvidenceReference, QualificationStatus);
GO
IF EXISTS (SELECT 1 FROM config.SourceDataEvent t JOIN #Seed_Event s ON s.EventCode = t.EventCode
           WHERE EXISTS (SELECT s.EventType, s.SalesChannel, s.RecordedDate, s.SuspectedAttributableMonth, s.EffectiveDate, s.Description, s.EvidenceReference, s.QualificationStatus EXCEPT SELECT t.EventType, t.SalesChannel, t.RecordedDate, t.SuspectedAttributableMonth, t.EffectiveDate, t.Description, t.EvidenceReference, t.QualificationStatus))
BEGIN
    RAISERROR(N'CONFLICT: config.SourceDataEvent already holds a different row for a seed EventCode. Nothing was changed.', 16, 1);
    SET NOEXEC ON;
END
GO
INSERT INTO config.SourceDataEvent (EventCode, EventType, SalesChannel, RecordedDate, SuspectedAttributableMonth, EffectiveDate, Description, EvidenceReference, QualificationStatus)
SELECT s.EventCode, s.EventType, s.SalesChannel, s.RecordedDate, s.SuspectedAttributableMonth, s.EffectiveDate, s.Description, s.EvidenceReference, s.QualificationStatus
FROM #Seed_Event s WHERE NOT EXISTS (SELECT 1 FROM config.SourceDataEvent t WHERE t.EventCode = s.EventCode);
GO

-- ===== 5. Comparison rules. IsActive = 1 only for approved policies. Implementation validation (ValidationStatus) stays NotValidated until gate G4.
SELECT * INTO #Seed_Rule FROM (VALUES
    (CAST('RESELLER_DAILY_WTD' AS varchar(40)), CAST(N'Reseller Daily and WTD' AS nvarchar(100)), CAST('ChannelPeriod' AS varchar(30)), CAST('Reseller' AS varchar(10)), CAST('Daily,WTD' AS varchar(50)), CAST('All' AS varchar(10)), CAST('All' AS varchar(15)), CAST(NULL AS varchar(40)), CAST('Suppress' AS varchar(10)),
        CAST(N'Daily and WTD variances are not shown when Reseller is included. Recorded reseller dates are not comparable at this granularity.' AS nvarchar(300)), CAST(10 AS int), CAST('Approved' AS varchar(20)), CAST(1 AS bit),
        CAST(N'docs/metrics.md section 8. Applies to Reseller-only and combined selections.' AS nvarchar(500))),
    ('DISPLACED_POSTING', N'Displaced 2011 reseller postings', 'DisplacedPosting', 'Reseller', 'All', 'All', 'CatalogFlag', 'IsDisplacedPostingAffected', 'Suppress',
        N'A comparison window includes reseller postings suspected to be recorded in a different month than the activity they represent; the variance is not shown.',
        20, 'PendingValidation', 0, N'Inactive until each KPI is validated (CMP-02), the affected-KPI criterion is approved and MetricCatalog flags are set.'),
    ('OUTSIDE_COVERAGE', N'Outside established historical coverage', 'Coverage', 'Reseller', 'All', 'All', 'All', NULL, 'Suppress',
        N'A comparison window extends beyond established historical coverage; the variance is not shown.',
        30, 'PendingApproval', 0, N'Inactive until coverage boundaries are validated and approved. Channel scope applies per channel when activated; add an Internet row then.'),
    ('PARTIAL_MONTH_RESELLER', N'Partial-month reseller reporting', 'PartialMonthChannel', 'Reseller', 'All', 'All', 'All', NULL, 'Warn',
        N'Reseller data for a partial month is shown as recorded.',
        40, 'Approved', 0, N'Approved but not applicable: none of the three planned reports allows partial months with reseller data.'),
    ('INTERNET_COMPOSITION', N'Internet order composition change', 'Composition', 'Internet', 'All', 'All', 'CatalogFlag', 'IsCompositionSensitive', 'Warn',
        N'Recorded Internet order composition changed between the comparison periods (cause not established). Interpret this metric''s variance with care.',
        50, 'Approved', 1, N'Variance is still shown. Applies when Internet is included in the effective channel selection, the CY window is after and the PY window before the event date, for metrics flagged IsCompositionSensitive.'),
    ('RESELLER_POSTING_CONCENTRATION', N'Reseller posting concentration', 'ChannelOnly', 'Reseller', 'All', 'All', 'All', NULL, 'Warn',
        N'Reseller sales are recorded on a small number of dates each month.',
        60, 'Approved', 1, N'Context-sensitive warning: shown only when Reseller is in the effective channel selection (never from row presence, never for Internet-only). Variance is not changed.')
) AS v (RuleCode, RuleName, TestType, ChannelScope, PeriodScope, CalendarTypeScope, MetricScope, MetricFlag, Action, Message, Precedence, ApprovalStatus, IsActive, Notes);
GO
-- Verified by the migrations instead: approval status, activation and notes of the rules activated by
-- 30_migrate_comparability_config.sql; action and message of the rules changed by 40_apply_warning_only_policy.sql.
IF EXISTS (SELECT 1 FROM config.ComparisonRule t JOIN #Seed_Rule s ON s.RuleCode = t.RuleCode
           WHERE EXISTS (SELECT s.RuleName, s.TestType, s.ChannelScope, s.PeriodScope, s.CalendarTypeScope, s.MetricScope, s.MetricFlag, s.Precedence
                         EXCEPT SELECT t.RuleName, t.TestType, t.ChannelScope, t.PeriodScope, t.CalendarTypeScope, t.MetricScope, t.MetricFlag, t.Precedence)
              OR (s.RuleCode NOT IN ('RESELLER_DAILY_WTD', 'DISPLACED_POSTING', 'OUTSIDE_COVERAGE')
                  AND EXISTS (SELECT s.Action, s.Message EXCEPT SELECT t.Action, t.Message))
              OR (s.RuleCode NOT IN ('DISPLACED_POSTING', 'OUTSIDE_COVERAGE')
                  AND EXISTS (SELECT s.ApprovalStatus, s.IsActive, s.Notes EXCEPT SELECT t.ApprovalStatus, t.IsActive, t.Notes)))
BEGIN
    RAISERROR(N'CONFLICT: config.ComparisonRule already holds a different row for a seed RuleCode. Nothing was changed.', 16, 1);
    SET NOEXEC ON;
END
GO
INSERT INTO config.ComparisonRule (RuleCode, RuleName, TestType, ChannelScope, PeriodScope, CalendarTypeScope, MetricScope, MetricFlag, Action, Message, Precedence, ApprovalStatus, IsActive, Notes)
SELECT s.RuleCode, s.RuleName, s.TestType, s.ChannelScope, s.PeriodScope, s.CalendarTypeScope, s.MetricScope, s.MetricFlag, s.Action, s.Message, s.Precedence, s.ApprovalStatus, s.IsActive, s.Notes
FROM #Seed_Rule s WHERE NOT EXISTS (SELECT 1 FROM config.ComparisonRule t WHERE t.RuleCode = s.RuleCode);
GO

-- ===== 6. Metric catalog: approved metrics only (docs/metrics.md section 2). "Under consideration" metrics are not seeded.
-- PROVISIONAL (approved 2026-12-09 for review during DAX development): FormatString values (no currency symbol);
-- Standard Product Cost favorable direction = Neutral; Active Consumers / Active Resellers IsCompositionSensitive = NULL (undetermined).
-- IsCompositionSensitive = 1 for the approved list (Orders, Units Sold, Active Customers). IsDisplacedPostingAffected = NULL for all until CMP-02.
SELECT * INTO #Seed_Metric FROM (VALUES
    (CAST('NET_SALES' AS varchar(30)), CAST(N'Net Sales' AS nvarchar(60)), CAST('PrimaryKpi' AS varchar(15)), CAST(N'Sales' AS nvarchar(50)), CAST(N'#,0' AS nvarchar(50)), CAST('Increase' AS varchar(10)), CAST('Absolute' AS varchar(20)), CAST(1 AS bit), CAST(10 AS int), CAST(NULL AS bit)),
    ('GROSS_PROFIT',          N'Gross Profit',          'PrimaryKpi', N'Profitability', N'#,0',  'Increase', 'Absolute',         1, 20, NULL),
    ('GROSS_MARGIN_PCT',      N'Gross Margin %',        'PrimaryKpi', N'Profitability', N'0.0%', 'Increase', 'PercentagePoints', 0, 30, NULL),
    ('ORDERS',                N'Orders',                'PrimaryKpi', N'Volume',        N'#,0',  'Increase', 'Absolute',         1, 40, 1),
    ('UNITS_SOLD',            N'Units Sold',            'PrimaryKpi', N'Volume',        N'#,0',  'Increase', 'Absolute',         1, 50, 1),
    ('ACTIVE_CUSTOMERS',      N'Active Customers',      'PrimaryKpi', N'Customers',     N'#,0',  'Increase', 'Absolute',         1, 60, 1),
    ('ACTIVE_CONSUMERS',      N'Active Consumers',      'Supporting', N'Customers',     N'#,0',  'Increase', 'Absolute',         1, 70, NULL),
    ('ACTIVE_RESELLERS',      N'Active Resellers',      'Supporting', N'Customers',     N'#,0',  'Increase', 'Absolute',         1, 80, NULL),
    ('STANDARD_PRODUCT_COST', N'Standard Product Cost', 'Supporting', N'Profitability', N'#,0',  'Neutral',  'Absolute',         1, 90, NULL)
) AS v (MetricCode, MeasureName, MetricRole, DisplayFolder, FormatString, FavorableDirection, VarianceUnit, SupportsRelativeVariance, SortOrder, IsCompositionSensitive);
GO
IF EXISTS (SELECT 1 FROM config.MetricCatalog t JOIN #Seed_Metric s ON s.MetricCode = t.MetricCode
           WHERE EXISTS (SELECT s.MeasureName, s.MetricRole, s.DisplayFolder, s.FormatString, s.FavorableDirection, s.VarianceUnit, s.SupportsRelativeVariance, s.SortOrder, s.IsCompositionSensitive
                         EXCEPT SELECT t.MeasureName, t.MetricRole, t.DisplayFolder, t.FormatString, t.FavorableDirection, t.VarianceUnit, t.SupportsRelativeVariance, t.SortOrder, t.IsCompositionSensitive))
BEGIN
    RAISERROR(N'CONFLICT: config.MetricCatalog already holds a different row for a seed MetricCode. Nothing was changed.', 16, 1);
    SET NOEXEC ON;
END
GO
INSERT INTO config.MetricCatalog (MetricCode, MeasureName, MetricRole, DisplayFolder, FormatString, FavorableDirection, VarianceUnit, SupportsRelativeVariance, SortOrder, IsDisplacedPostingAffected, IsCompositionSensitive, ApprovalStatus, Notes)
SELECT s.MetricCode, s.MeasureName, s.MetricRole, s.DisplayFolder, s.FormatString, s.FavorableDirection, s.VarianceUnit, s.SupportsRelativeVariance, s.SortOrder, NULL, s.IsCompositionSensitive, 'Approved',
       N'PROVISIONAL: format string, favorable direction (Standard Product Cost) and undetermined flags to be reviewed during DAX development.'
FROM #Seed_Metric s WHERE NOT EXISTS (SELECT 1 FROM config.MetricCatalog t WHERE t.MetricCode = s.MetricCode);
GO
