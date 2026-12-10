/*
  40_apply_warning_only_policy.sql
  PURPOSE  Apply the stakeholder-approved change from variance suppression to variance transparency
           (2026-12-09): every comparability rule warns; none suppresses a variance. Mathematical
           safeguards (missing CY or PY, PY zero or negative) are measure logic and are not affected.
  CONTEXT  AdventureWorks_Reporting. Depends on 30_migrate_comparability_config.sql.
  CHANGES  RESELLER_DAILY_WTD, DISPLACED_POSTING, OUTSIDE_COVERAGE, OUTSIDE_COVERAGE_INTERNET:
           Action Suppress -> Warn, and a message that states potential (not proven) impact.
           Rule name, scope, precedence, approval status, activation and notes are unchanged.
  HISTORY  The previous definition of each rule is kept as an inactive row, RuleCode + '_V1'.
  SAFETY   All-or-nothing transaction. Re-running changes nothing. A rule that is neither in its
           previous nor its new state makes the script fail without changes. No DELETE or DROP.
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

DECLARE @Change TABLE (RuleCode varchar(40), OldMessage nvarchar(300), NewMessage nvarchar(300));
INSERT @Change VALUES
    ('RESELLER_DAILY_WTD',
     N'Daily and WTD variances are not shown when Reseller is included. Recorded reseller dates are not comparable at this granularity.',
     N'Reseller sales are recorded on only one or two dates a month, so Daily and WTD comparisons may not reflect like-for-like activity.'),
    ('DISPLACED_POSTING',
     N'A comparison window includes reseller postings suspected to be recorded in a different month than the activity they represent; the variance is not shown.',
     N'Some 2011 reseller postings are suspected to be recorded in a different month than their activity. This comparison may be affected; values are shown as recorded.'),
    ('OUTSIDE_COVERAGE',
     N'A comparison window extends beyond established historical coverage; the variance is not shown.',
     N'A comparison window extends beyond accepted Reseller historical coverage. Data may be incomplete; interpret the variance with care.'),
    ('OUTSIDE_COVERAGE_INTERNET',
     N'A comparison window extends beyond established historical coverage; the variance is not shown.',
     N'A comparison window extends beyond accepted Internet historical coverage. Data may be incomplete; interpret the variance with care.');

-- ===== Preconditions
IF EXISTS (SELECT 1 FROM @Change c
           WHERE NOT EXISTS (SELECT 1 FROM config.ComparisonRule t
                             WHERE t.RuleCode = c.RuleCode AND t.ApprovalStatus = 'Approved' AND t.IsActive = 1
                               AND (   (t.Action = 'Suppress' AND t.Message = c.OldMessage)
                                    OR (t.Action = 'Warn'     AND t.Message = c.NewMessage))))
    THROW 50011, N'CONFLICT: a rule to be changed is missing or in an unexpected state. Nothing was changed.', 1;

-- A history row must exist exactly when its rule has already been changed, and must hold the old definition.
IF EXISTS (SELECT 1 FROM @Change c
           JOIN config.ComparisonRule t ON t.RuleCode = c.RuleCode
           LEFT JOIN config.ComparisonRule h ON h.RuleCode = CONCAT(c.RuleCode, '_V1')
           WHERE (t.Action = 'Suppress' AND h.RuleCode IS NOT NULL)
              OR (t.Action = 'Warn' AND (h.RuleCode IS NULL OR h.IsActive <> 0 OR h.Action <> 'Suppress' OR h.Message <> c.OldMessage)))
    THROW 50012, N'CONFLICT: rule history is inconsistent with the current rules. Nothing was changed.', 1;

-- ===== Apply
DECLARE @HistoryAdded int, @RulesChanged int;

BEGIN TRANSACTION;

INSERT INTO config.ComparisonRule (RuleCode, RuleName, TestType, ChannelScope, PeriodScope, CalendarTypeScope, MetricScope, MetricFlag, Action, Message, Precedence, ApprovalStatus, ValidationStatus, IsActive, Notes)
SELECT CONCAT(t.RuleCode, '_V1'), t.RuleName, t.TestType, t.ChannelScope, t.PeriodScope, t.CalendarTypeScope, t.MetricScope, t.MetricFlag, t.Action, t.Message, t.Precedence, t.ApprovalStatus, t.ValidationStatus, 0,
       LEFT(CONCAT(N'SUPERSEDED 2026-12-09 by the warning-only policy; history only. Previous notes: ', t.Notes), 500)
FROM config.ComparisonRule t JOIN @Change c ON c.RuleCode = t.RuleCode
WHERE t.Action = 'Suppress';
SET @HistoryAdded = @@ROWCOUNT;

UPDATE t SET Action = 'Warn', Message = c.NewMessage
FROM config.ComparisonRule t JOIN @Change c ON c.RuleCode = t.RuleCode
WHERE t.Action = 'Suppress';
SET @RulesChanged = @@ROWCOUNT;

COMMIT TRANSACTION;

PRINT CONCAT('40_apply_warning_only_policy: history rows added ', @HistoryAdded, ', rules changed to Warn ', @RulesChanged);
GO
