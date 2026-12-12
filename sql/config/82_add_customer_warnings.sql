/*
  82_add_customer_warnings.sql
  PURPOSE  Customer Analytics comparability warnings (Step 28.2, 2026-12-11), using the existing warning framework
           (config.ComparisonRule evaluated by Calc_Comparison[Comparison Message]) without changing any existing
           table, constraint, rule or event.
  CONTEXT  AdventureWorks_Reporting. Depends on 10_create_config_tables.sql and 81_add_customer_metrics.sql.
  CHANGES  1) Two new child tables that NARROW a rule; a rule without child rows is unrestricted, so every existing
              rule behaves exactly as before:
                config.ComparisonRuleMetric     the rule applies only to the listed metrics (MetricCatalog codes)
                config.ComparisonRuleCondition  the rule applies only when every listed date condition holds:
                  WindowStartsBefore  the CY or the PY window starts before BoundaryDate
                  WindowsStraddle     the CY window ends on or after BoundaryDate and the PY window ends before it
           2) Three Internet warning rules (TestType ChannelOnly, MetricScope All; narrowed by the child tables):
                CUSTOMER_FIRST_OBSERVED     New Customers, Returning Customers, Returning Customer Share %; always
                INTERNET_REPEAT_HISTORY     Returning Customers, Returning Customer Share %; a window starts before
                                            2012-12-28, the first recorded repeat Internet order
                INTERNET_ACQUISITION_STEP   New Customers, Returning Customer Share %, Orders per Active Customer,
                                            Net Sales per Active Customer; CY and PY on opposite sides of 2013-01-28,
                                            when first purchases rose from about 10 to about 37 a day
           Boundaries are source findings (docs/data-discovery.md section 12), not reporting choices. The existing
           Internet composition warning already covers the five customer metrics through IsCompositionSensitive.
           Warnings never change a value.
  SAFETY   All-or-nothing transaction. Tables created only if absent; rows inserted only if absent; an existing row
           with a seed key that differs makes the script fail without changes. No UPDATE, DELETE or DROP.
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
IF OBJECT_ID(N'config.ComparisonRuleMetric', N'U') IS NULL
BEGIN
    CREATE TABLE config.ComparisonRuleMetric
    (
        RuleCode   varchar(40) NOT NULL CONSTRAINT FK_ComparisonRuleMetric_Rule REFERENCES config.ComparisonRule (RuleCode),
        MetricCode varchar(30) NOT NULL CONSTRAINT FK_ComparisonRuleMetric_Metric REFERENCES config.MetricCatalog (MetricCode),
        CONSTRAINT PK_ComparisonRuleMetric PRIMARY KEY (RuleCode, MetricCode)
    );
END
GO
IF OBJECT_ID(N'config.ComparisonRuleCondition', N'U') IS NULL
BEGIN
    CREATE TABLE config.ComparisonRuleCondition
    (
        RuleCode          varchar(40)   NOT NULL CONSTRAINT FK_ComparisonRuleCondition_Rule REFERENCES config.ComparisonRule (RuleCode),
        ConditionType     varchar(30)   NOT NULL CONSTRAINT CK_ComparisonRuleCondition_Type CHECK (ConditionType IN ('WindowStartsBefore', 'WindowsStraddle')),
        BoundaryDate      date          NOT NULL,
        Basis             nvarchar(500) NOT NULL,
        EvidenceReference nvarchar(200) NOT NULL,
        CONSTRAINT PK_ComparisonRuleCondition PRIMARY KEY (RuleCode, ConditionType, BoundaryDate)
    );
END
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @Rule TABLE (RuleCode varchar(40), RuleName nvarchar(100), Message nvarchar(300), Precedence int, Notes nvarchar(500));
INSERT INTO @Rule VALUES
    ('INTERNET_REPEAT_HISTORY', N'No recorded repeat Internet purchases before 2012-12-28',
     N'No repeat Internet purchases are recorded before 2012-12-28, so returning customers in a window starting earlier reflect this source pattern rather than customer behavior.',
     52, N'Approved 2026-12-11 (Step 28.2). Boundary: first Internet order with Order Sequence 2 or more (docs/data-discovery.md section 12).'),
    ('INTERNET_ACQUISITION_STEP', N'Internet first-purchase volume step from 2013-01-28',
     N'Recorded first purchases rose from about 10 to about 37 a day from 2013-01-28 (cause not established); the comparison periods fall on different sides of this change.',
     54, N'Approved 2026-12-11 (Step 28.2). Boundary: daily first observed customers 3-10 until 2013-01-27, 35-56 from 2013-01-28.'),
    ('CUSTOMER_FIRST_OBSERVED', N'First observed purchase, not confirmed acquisition',
     N'New and returning status uses the first recorded purchase (records start 2010-12-29), not confirmed acquisition; earlier purchases are not visible.',
     70, N'Approved 2026-12-11 (Step 28.2). Applies to every window: no evidence start is applied (decision 2026-12-11).');

DECLARE @RuleMetric TABLE (RuleCode varchar(40), MetricCode varchar(30));
INSERT INTO @RuleMetric VALUES
    ('CUSTOMER_FIRST_OBSERVED', 'NEW_CUSTOMERS'), ('CUSTOMER_FIRST_OBSERVED', 'RETURNING_CUSTOMERS'), ('CUSTOMER_FIRST_OBSERVED', 'RETURNING_CUSTOMER_SHARE'),
    ('INTERNET_REPEAT_HISTORY', 'RETURNING_CUSTOMERS'), ('INTERNET_REPEAT_HISTORY', 'RETURNING_CUSTOMER_SHARE'),
    ('INTERNET_ACQUISITION_STEP', 'NEW_CUSTOMERS'), ('INTERNET_ACQUISITION_STEP', 'RETURNING_CUSTOMER_SHARE'),
    ('INTERNET_ACQUISITION_STEP', 'ORDERS_PER_ACTIVE_CUSTOMER'), ('INTERNET_ACQUISITION_STEP', 'NET_SALES_PER_ACTIVE_CUSTOMER');

DECLARE @Condition TABLE (RuleCode varchar(40), ConditionType varchar(30), BoundaryDate date, Basis nvarchar(500));
INSERT INTO @Condition VALUES
    ('INTERNET_REPEAT_HISTORY', 'WindowStartsBefore', '2012-12-28', N'Earliest Internet order that is not the customer''s first observed order (44 repeat orders 2012-12-28..31; none earlier).'),
    ('INTERNET_ACQUISITION_STEP', 'WindowsStraddle', '2013-01-28', N'Daily first observed Internet customers: about 10.5 a day in January 2013 to 2013-01-27, 41 on 2013-01-28, about 38 a day in February and March 2013.');

BEGIN TRANSACTION;

IF EXISTS (SELECT 1 FROM @Rule s JOIN config.ComparisonRule t ON t.RuleCode = s.RuleCode
           WHERE EXISTS (SELECT s.RuleName, CAST('ChannelOnly' AS varchar(30)), CAST('Internet' AS varchar(10)), CAST('All' AS varchar(50)), CAST('All' AS varchar(10)), CAST('All' AS varchar(15)), CAST('Warn' AS varchar(10)), s.Message, s.Precedence, CAST('Approved' AS varchar(20)), CAST(1 AS bit)
                         EXCEPT
                         SELECT t.RuleName, t.TestType, t.ChannelScope, t.PeriodScope, t.CalendarTypeScope, t.MetricScope, t.Action, t.Message, t.Precedence, t.ApprovalStatus, t.IsActive))
    THROW 50082, N'CONFLICT: config.ComparisonRule already holds a different row for a customer warning code. Nothing was changed.', 1;
IF EXISTS (SELECT 1 FROM config.ComparisonRuleCondition t JOIN @Rule r ON r.RuleCode = t.RuleCode
           WHERE NOT EXISTS (SELECT 1 FROM @Condition s WHERE s.RuleCode = t.RuleCode AND s.ConditionType = t.ConditionType AND s.BoundaryDate = t.BoundaryDate))
    THROW 50083, N'CONFLICT: config.ComparisonRuleCondition holds an unexpected condition for a customer warning. Nothing was changed.', 1;
IF EXISTS (SELECT 1 FROM config.ComparisonRuleMetric t JOIN @Rule r ON r.RuleCode = t.RuleCode
           WHERE NOT EXISTS (SELECT 1 FROM @RuleMetric s WHERE s.RuleCode = t.RuleCode AND s.MetricCode = t.MetricCode))
    THROW 50084, N'CONFLICT: config.ComparisonRuleMetric holds an unexpected metric for a customer warning. Nothing was changed.', 1;

INSERT INTO config.ComparisonRule (RuleCode, RuleName, TestType, ChannelScope, PeriodScope, CalendarTypeScope, MetricScope, MetricFlag, Action, Message, Precedence, ApprovalStatus, ValidationStatus, IsActive, Notes)
SELECT s.RuleCode, s.RuleName, 'ChannelOnly', 'Internet', 'All', 'All', 'All', NULL, 'Warn', s.Message, s.Precedence, 'Approved', 'NotValidated', 1, s.Notes
FROM @Rule s WHERE NOT EXISTS (SELECT 1 FROM config.ComparisonRule t WHERE t.RuleCode = s.RuleCode);
DECLARE @Rules int = @@ROWCOUNT;

INSERT INTO config.ComparisonRuleMetric (RuleCode, MetricCode)
SELECT s.RuleCode, s.MetricCode FROM @RuleMetric s
WHERE NOT EXISTS (SELECT 1 FROM config.ComparisonRuleMetric t WHERE t.RuleCode = s.RuleCode AND t.MetricCode = s.MetricCode);
DECLARE @Metrics int = @@ROWCOUNT;

INSERT INTO config.ComparisonRuleCondition (RuleCode, ConditionType, BoundaryDate, Basis, EvidenceReference)
SELECT s.RuleCode, s.ConditionType, s.BoundaryDate, s.Basis, N'docs/data-discovery.md section 12' FROM @Condition s
WHERE NOT EXISTS (SELECT 1 FROM config.ComparisonRuleCondition t WHERE t.RuleCode = s.RuleCode AND t.ConditionType = s.ConditionType AND t.BoundaryDate = s.BoundaryDate);
DECLARE @Conditions int = @@ROWCOUNT;

COMMIT TRANSACTION;

PRINT CONCAT('82_add_customer_warnings: rules ', @Rules, ', rule metrics ', @Metrics, ', conditions ', @Conditions);
GO
