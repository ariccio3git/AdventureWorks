/*
  10_create_config_tables.sql
  PURPOSE  Create the six config tables if absent. Never drops or alters.
  CONTEXT  AdventureWorks_Reporting. Depends on 02_create_schemas.sql.
  NOTE     Structure changes after first deployment are new reviewed migration scripts.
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

-- 1. Reporting cutoff: history retained, at most one active approved row (filtered unique index).
IF OBJECT_ID(N'config.ReportingCutoff', N'U') IS NULL
BEGIN
    CREATE TABLE config.ReportingCutoff
    (
        ReportingCutoffId int IDENTITY(1,1) NOT NULL CONSTRAINT PK_ReportingCutoff PRIMARY KEY,
        CutoffDate        date           NOT NULL,
        ApprovalStatus    varchar(20)    NOT NULL CONSTRAINT CK_ReportingCutoff_Status CHECK (ApprovalStatus IN ('Approved', 'Superseded')),
        ApprovedDate      date           NOT NULL,
        ApprovalReference nvarchar(200)  NOT NULL,
        Rationale         nvarchar(1000) NOT NULL,
        IsActive          bit            NOT NULL CONSTRAINT DF_ReportingCutoff_IsActive DEFAULT (0),
        SupersededDate    date           NULL,
        CreatedAtUtc      datetime2(0)   NOT NULL CONSTRAINT DF_ReportingCutoff_Created DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT CK_ReportingCutoff_ActiveApproved CHECK (IsActive = 0 OR ApprovalStatus = 'Approved')
    );
    CREATE UNIQUE INDEX UX_ReportingCutoff_OneActive ON config.ReportingCutoff (IsActive) WHERE IsActive = 1;
END
GO

-- 2. Report date-selection profiles. Deferred profiles carry no earliest date.
IF OBJECT_ID(N'config.DateSelectionProfile', N'U') IS NULL
BEGIN
    CREATE TABLE config.DateSelectionProfile
    (
        ProfileCode           varchar(30)   NOT NULL CONSTRAINT PK_DateSelectionProfile PRIMARY KEY,
        ReportName            nvarchar(100) NOT NULL,
        SelectionGranularity  varchar(10)   NOT NULL CONSTRAINT CK_DateSelectionProfile_Gran CHECK (SelectionGranularity IN ('MonthEnd', 'Day')),
        EarliestSelectableDate date         NULL,
        AllowsPartialMonths   bit           NOT NULL,
        ApprovalStatus        varchar(20)   NOT NULL CONSTRAINT CK_DateSelectionProfile_Status CHECK (ApprovalStatus IN ('Approved', 'Deferred')),
        Notes                 nvarchar(500) NULL,
        CONSTRAINT CK_DateSelectionProfile_Approved CHECK (ApprovalStatus <> 'Approved' OR EarliestSelectableDate IS NOT NULL)
    );
END
GO

-- 3. Established historical coverage per channel. Rows are usable only when IsActive = 1 and ValidationStatus = 'Approved'.
IF OBJECT_ID(N'config.CoverageBoundary', N'U') IS NULL
BEGIN
    CREATE TABLE config.CoverageBoundary
    (
        CoverageBoundaryId int IDENTITY(1,1) NOT NULL CONSTRAINT PK_CoverageBoundary PRIMARY KEY,
        SalesChannel       varchar(10)   NOT NULL CONSTRAINT CK_CoverageBoundary_Channel CHECK (SalesChannel IN ('Internet', 'Reseller')),
        CoverageStartDate  date          NULL,
        CoverageEndDate    date          NULL,
        Basis              nvarchar(500) NULL,
        ValidationStatus   varchar(30)   NOT NULL CONSTRAINT CK_CoverageBoundary_Status CHECK (ValidationStatus IN ('PendingValidation', 'Validated', 'Approved')),
        IsActive           bit           NOT NULL CONSTRAINT DF_CoverageBoundary_IsActive DEFAULT (0),
        CONSTRAINT CK_CoverageBoundary_Approved CHECK (ValidationStatus <> 'Approved' OR (CoverageStartDate IS NOT NULL AND CoverageEndDate IS NOT NULL)),
        CONSTRAINT CK_CoverageBoundary_Active CHECK (IsActive = 0 OR ValidationStatus = 'Approved')
    );
    CREATE UNIQUE INDEX UX_CoverageBoundary_OneActivePerChannel ON config.CoverageBoundary (SalesChannel) WHERE IsActive = 1;
END
GO

-- 4. Verified source data events. Attributions are qualified metadata, not established facts.
IF OBJECT_ID(N'config.SourceDataEvent', N'U') IS NULL
BEGIN
    CREATE TABLE config.SourceDataEvent
    (
        SourceDataEventId        int IDENTITY(1,1) NOT NULL CONSTRAINT PK_SourceDataEvent PRIMARY KEY,
        EventCode                varchar(40)   NOT NULL CONSTRAINT UQ_SourceDataEvent_Code UNIQUE,
        EventType                varchar(30)   NOT NULL CONSTRAINT CK_SourceDataEvent_Type CHECK (EventType IN ('DisplacedPosting', 'CompositionChange')),
        SalesChannel             varchar(10)   NOT NULL CONSTRAINT CK_SourceDataEvent_Channel CHECK (SalesChannel IN ('Internet', 'Reseller')),
        RecordedDate             date          NULL,  -- DisplacedPosting: date the transactions are recorded
        SuspectedAttributableMonth date        NULL,  -- DisplacedPosting: first day of the suspected month (qualified, unverified)
        EffectiveDate            date          NULL,  -- CompositionChange: first date of the changed pattern
        Description              nvarchar(1000) NOT NULL,
        EvidenceReference        nvarchar(200) NOT NULL,
        QualificationStatus      varchar(30)   NOT NULL CONSTRAINT CK_SourceDataEvent_Qual CHECK (QualificationStatus IN ('Suspected', 'ObservedCauseUnverified')),
        IsActive                 bit           NOT NULL CONSTRAINT DF_SourceDataEvent_IsActive DEFAULT (1),
        CONSTRAINT CK_SourceDataEvent_Shape CHECK
        (   (EventType = 'DisplacedPosting'  AND RecordedDate IS NOT NULL AND SuspectedAttributableMonth IS NOT NULL AND EffectiveDate IS NULL)
         OR (EventType = 'CompositionChange' AND EffectiveDate IS NOT NULL AND RecordedDate IS NULL AND SuspectedAttributableMonth IS NULL))
    );
END
GO

-- 5. Comparability rules. Only rows with IsActive = 1 (which requires ApprovalStatus = 'Approved') are evaluated.
IF OBJECT_ID(N'config.ComparisonRule', N'U') IS NULL
BEGIN
    CREATE TABLE config.ComparisonRule
    (
        ComparisonRuleId   int IDENTITY(1,1) NOT NULL CONSTRAINT PK_ComparisonRule PRIMARY KEY,
        RuleCode           varchar(40)   NOT NULL CONSTRAINT UQ_ComparisonRule_Code UNIQUE,
        RuleName           nvarchar(100) NOT NULL,
        TestType           varchar(30)   NOT NULL CONSTRAINT CK_ComparisonRule_Test CHECK (TestType IN ('ChannelPeriod', 'DisplacedPosting', 'Coverage', 'PartialMonthChannel', 'Composition', 'ChannelOnly')),
        ChannelScope       varchar(10)   NOT NULL CONSTRAINT CK_ComparisonRule_Channel CHECK (ChannelScope IN ('Reseller', 'Internet')),
        PeriodScope        varchar(50)   NOT NULL,  -- comma list of periods, or 'All'
        CalendarTypeScope  varchar(10)   NOT NULL CONSTRAINT DF_ComparisonRule_Cal DEFAULT ('All') CONSTRAINT CK_ComparisonRule_Cal CHECK (CalendarTypeScope IN ('All', 'Fiscal', 'Calendar')),
        MetricScope        varchar(15)   NOT NULL CONSTRAINT CK_ComparisonRule_MetricScope CHECK (MetricScope IN ('All', 'CatalogFlag')),
        MetricFlag         varchar(40)   NULL CONSTRAINT CK_ComparisonRule_Flag CHECK (MetricFlag IN ('IsDisplacedPostingAffected', 'IsCompositionSensitive')),
        Action             varchar(10)   NOT NULL CONSTRAINT CK_ComparisonRule_Action CHECK (Action IN ('Suppress', 'Warn')),
        Message            nvarchar(300) NOT NULL,
        Precedence         int           NOT NULL,  -- lower evaluates first
        ApprovalStatus     varchar(20)   NOT NULL CONSTRAINT CK_ComparisonRule_Approval CHECK (ApprovalStatus IN ('Approved', 'PendingValidation', 'PendingApproval')),
        ValidationStatus   varchar(20)   NOT NULL CONSTRAINT DF_ComparisonRule_Val DEFAULT ('NotValidated') CONSTRAINT CK_ComparisonRule_Val CHECK (ValidationStatus IN ('NotValidated', 'Validated')),
        IsActive           bit           NOT NULL CONSTRAINT DF_ComparisonRule_IsActive DEFAULT (0),
        Notes              nvarchar(500) NULL,
        CONSTRAINT CK_ComparisonRule_Active CHECK (IsActive = 0 OR ApprovalStatus = 'Approved'),
        CONSTRAINT CK_ComparisonRule_FlagShape CHECK ((MetricScope = 'CatalogFlag' AND MetricFlag IS NOT NULL) OR (MetricScope = 'All' AND MetricFlag IS NULL))
    );
END
GO

-- 6. Metric catalog. NULL sensitivity flag = not yet determined (never assumed 0).
IF OBJECT_ID(N'config.MetricCatalog', N'U') IS NULL
BEGIN
    CREATE TABLE config.MetricCatalog
    (
        MetricCode                 varchar(30)   NOT NULL CONSTRAINT PK_MetricCatalog PRIMARY KEY,
        MeasureName                nvarchar(60)  NOT NULL CONSTRAINT UQ_MetricCatalog_Name UNIQUE,
        MetricRole                 varchar(15)   NOT NULL CONSTRAINT CK_MetricCatalog_Role CHECK (MetricRole IN ('PrimaryKpi', 'Supporting')),
        DisplayFolder              nvarchar(50)  NOT NULL,
        FormatString               nvarchar(50)  NOT NULL,
        FavorableDirection         varchar(10)   NOT NULL CONSTRAINT CK_MetricCatalog_Dir CHECK (FavorableDirection IN ('Increase', 'Decrease', 'Neutral')),
        VarianceUnit               varchar(20)   NOT NULL CONSTRAINT CK_MetricCatalog_Unit CHECK (VarianceUnit IN ('Absolute', 'PercentagePoints')),
        SupportsRelativeVariance   bit           NOT NULL,
        SortOrder                  int           NOT NULL,
        IsDisplacedPostingAffected bit           NULL,  -- pending validation CMP-02
        IsCompositionSensitive     bit           NULL,
        ApprovalStatus             varchar(20)   NOT NULL CONSTRAINT CK_MetricCatalog_Approval CHECK (ApprovalStatus IN ('Approved', 'PendingApproval')),
        Notes                      nvarchar(500) NULL
    );
END
GO
