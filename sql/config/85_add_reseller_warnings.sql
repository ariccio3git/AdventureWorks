/*
  85_add_reseller_warnings.sql
  PURPOSE  Reseller & Sales Force comparability warnings (Step 29.2, 2026-12-12) in the existing warning framework.
  CONTEXT  AdventureWorks_Reporting. Depends on 82_add_customer_warnings.sql (rule-metric child table) and 84.
  CHANGES  Two Reseller warning rules (TestType ChannelOnly), each narrowed to its metrics:
             ACCOUNT_FIRST_OBSERVED   New, Returning and Reactivated Accounts; always
             QUOTA_BASIS_UNCONFIRMED  Sales Quota, Quota Attainment %, Quota Variance; always
           Quota guards that depend on the filter context or on which quarters are complete are model logic, not rules.
           Warnings never change a value. No existing table, rule or event is changed.
  SAFETY   All-or-nothing transaction. Rows inserted only if absent; an existing row with a seed key that differs, or an
           unexpected metric on a seeded rule, makes the script fail without changes. No UPDATE, DELETE or DROP.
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

DECLARE @Rule TABLE (RuleCode varchar(40), RuleName nvarchar(100), Message nvarchar(300), Precedence int, Notes nvarchar(500));
INSERT INTO @Rule VALUES
    ('ACCOUNT_FIRST_OBSERVED', N'First observed order, not confirmed acquisition',
     N'Account status uses the first recorded order (records start 2010-12-29), not confirmed acquisition; earlier purchases are not visible.',
     72, N'Approved 2026-12-12 (Step 29.2). Applies to every window: no evidence start is applied.'),
    ('QUOTA_BASIS_UNCONFIRMED', N'Quota currency and revenue basis not confirmed',
     N'The source does not state the currency or revenue basis of sales quotas; attainment assumes they match Net Sales.',
     74, N'Approved 2026-12-12 (Step 29.2). FactSalesQuota has no currency column or descriptive metadata.');

DECLARE @RuleMetric TABLE (RuleCode varchar(40), MetricCode varchar(30));
INSERT INTO @RuleMetric VALUES
    ('ACCOUNT_FIRST_OBSERVED', 'NEW_ACCOUNTS'), ('ACCOUNT_FIRST_OBSERVED', 'RETURNING_ACCOUNTS'), ('ACCOUNT_FIRST_OBSERVED', 'REACTIVATED_ACCOUNTS'),
    ('QUOTA_BASIS_UNCONFIRMED', 'SALES_QUOTA'), ('QUOTA_BASIS_UNCONFIRMED', 'QUOTA_ATTAINMENT'), ('QUOTA_BASIS_UNCONFIRMED', 'QUOTA_VARIANCE');

BEGIN TRANSACTION;

IF EXISTS (SELECT 1 FROM @Rule s JOIN config.ComparisonRule t ON t.RuleCode = s.RuleCode
           WHERE EXISTS (SELECT s.RuleName, CAST('ChannelOnly' AS varchar(30)), CAST('Reseller' AS varchar(10)), CAST('All' AS varchar(50)), CAST('All' AS varchar(10)), CAST('All' AS varchar(15)), CAST('Warn' AS varchar(10)), s.Message, s.Precedence, CAST('Approved' AS varchar(20)), CAST(1 AS bit)
                         EXCEPT
                         SELECT t.RuleName, t.TestType, t.ChannelScope, t.PeriodScope, t.CalendarTypeScope, t.MetricScope, t.Action, t.Message, t.Precedence, t.ApprovalStatus, t.IsActive))
    THROW 50092, N'CONFLICT: config.ComparisonRule already holds a different row for a reseller warning code. Nothing was changed.', 1;
IF EXISTS (SELECT 1 FROM config.ComparisonRuleMetric t JOIN @Rule r ON r.RuleCode = t.RuleCode
           WHERE NOT EXISTS (SELECT 1 FROM @RuleMetric s WHERE s.RuleCode = t.RuleCode AND s.MetricCode = t.MetricCode))
    THROW 50093, N'CONFLICT: config.ComparisonRuleMetric holds an unexpected metric for a reseller warning. Nothing was changed.', 1;

INSERT INTO config.ComparisonRule (RuleCode, RuleName, TestType, ChannelScope, PeriodScope, CalendarTypeScope, MetricScope, MetricFlag, Action, Message, Precedence, ApprovalStatus, ValidationStatus, IsActive, Notes)
SELECT s.RuleCode, s.RuleName, 'ChannelOnly', 'Reseller', 'All', 'All', 'All', NULL, 'Warn', s.Message, s.Precedence, 'Approved', 'NotValidated', 1, s.Notes
FROM @Rule s WHERE NOT EXISTS (SELECT 1 FROM config.ComparisonRule t WHERE t.RuleCode = s.RuleCode);
DECLARE @Rules int = @@ROWCOUNT;

INSERT INTO config.ComparisonRuleMetric (RuleCode, MetricCode)
SELECT s.RuleCode, s.MetricCode FROM @RuleMetric s
WHERE NOT EXISTS (SELECT 1 FROM config.ComparisonRuleMetric t WHERE t.RuleCode = s.RuleCode AND t.MetricCode = s.MetricCode);
DECLARE @Metrics int = @@ROWCOUNT;

COMMIT TRANSACTION;

PRINT CONCAT('85_add_reseller_warnings: rules ', @Rules, ', rule metrics ', @Metrics);
GO
