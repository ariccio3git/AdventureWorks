/*
  70_config_state.sql
  PURPOSE  Canonical dump of all config data, excluding identity values and creation timestamps,
           so two deployments can be compared line by line. Read-only.
  CONTEXT  AdventureWorks_Reporting.
*/
USE [AdventureWorks_Reporting];
GO
SET NOCOUNT ON;
PRINT '=== ReportingCutoff';
SELECT CutoffDate, ApprovalStatus, ApprovedDate, ApprovalReference, Rationale, IsActive, SupersededDate FROM config.ReportingCutoff ORDER BY CutoffDate;
PRINT '=== DateSelectionProfile';
SELECT * FROM config.DateSelectionProfile ORDER BY ProfileCode;
PRINT '=== CoverageBoundary';
SELECT SalesChannel, CoverageStartDate, CoverageEndDate, Basis, ValidationStatus, IsActive FROM config.CoverageBoundary ORDER BY SalesChannel, IsActive;
PRINT '=== SourceDataEvent';
SELECT EventCode, EventType, SalesChannel, RecordedDate, SuspectedAttributableMonth, EffectiveDate, Description, EvidenceReference, QualificationStatus, IsActive FROM config.SourceDataEvent ORDER BY EventCode;
PRINT '=== ComparisonRule';
SELECT RuleCode, RuleName, TestType, ChannelScope, PeriodScope, CalendarTypeScope, MetricScope, MetricFlag, Action, Message, Precedence, ApprovalStatus, ValidationStatus, IsActive, Notes FROM config.ComparisonRule ORDER BY RuleCode;
PRINT '=== MetricCatalog';
SELECT * FROM config.MetricCatalog ORDER BY MetricCode;
PRINT '=== CustomerThreshold';
SELECT * FROM config.CustomerThreshold ORDER BY ThresholdType, SortOrder;
PRINT '=== ComparisonRuleMetric';
SELECT * FROM config.ComparisonRuleMetric ORDER BY RuleCode, MetricCode;
PRINT '=== ComparisonRuleCondition';
SELECT * FROM config.ComparisonRuleCondition ORDER BY RuleCode, ConditionType, BoundaryDate;
GO
PRINT '=== ResellerAccountThreshold';
SELECT * FROM config.ResellerAccountThreshold ORDER BY ThresholdType, SortOrder;
GO
