/*
  83_create_reseller_threshold.sql
  PURPOSE  Reseller & Sales Force thresholds as maintained configuration (approved 2026-12-12, Step 29.2), read by
           reporting.vw_Dim_Order (reactivation) and reporting.vw_Fact_ResellerSnapshot (status, trend, value tier).
           Kept apart from config.CustomerThreshold, whose rules are measured in days for Internet consumers.
  CONTEXT  AdventureWorks_Reporting. Depends on 02_create_schemas.sql.
  CHANGES  Creates config.ResellerAccountThreshold if absent and inserts the approved rows if absent:
             StatusBand      calendar months since the last order month (inclusive bounds):
                             Current 0-3, Overdue 4-6, Lapsed 7-12, Inactive 13+ (NULL upper bound is open-ended).
                             Inactive is descriptive only: it is not confirmed churn.
             Reactivation    an order placed 7 or more calendar months after the previous order (more than 6 months),
                             i.e. one that ends a Lapsed or Inactive spell.
             TrendTolerance  trailing-12-month Net Sales within +/- LowerBound percent of the prior 12 months is Stable
                             (inclusive).
             ValueTier       share of trailing-12-month Net Sales held by HIGHER-ranked accounts, in percent.
                             LowerBound inclusive, UpperBound EXCLUSIVE: A from 0, B from 50, C from 80. The account
                             that crosses a boundary therefore belongs to the higher tier.
  SAFETY   All-or-nothing transaction. Re-running changes nothing. An existing row with a seed code that differs makes
           the script fail without changes. No UPDATE, DELETE or DROP. A threshold change is a new reviewed script.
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
IF OBJECT_ID(N'config.ResellerAccountThreshold', N'U') IS NULL
BEGIN
    CREATE TABLE config.ResellerAccountThreshold
    (
        ThresholdCode  varchar(40)   NOT NULL CONSTRAINT PK_ResellerAccountThreshold PRIMARY KEY,
        ThresholdType  varchar(20)   NOT NULL CONSTRAINT CK_ResellerThreshold_Type CHECK (ThresholdType IN ('StatusBand', 'Reactivation', 'TrendTolerance', 'ValueTier')),
        BandLabel      nvarchar(40)  NOT NULL,
        LowerBound     int           NOT NULL CONSTRAINT CK_ResellerThreshold_Lower CHECK (LowerBound >= 0),
        UpperBound     int           NULL,
        Unit           varchar(10)   NOT NULL CONSTRAINT CK_ResellerThreshold_Unit CHECK (Unit IN ('Months', 'Percent')),
        SortOrder      int           NOT NULL,
        ApprovalStatus varchar(20)   NOT NULL CONSTRAINT CK_ResellerThreshold_Approval CHECK (ApprovalStatus IN ('Approved', 'PendingApproval')),
        IsActive       bit           NOT NULL CONSTRAINT DF_ResellerThreshold_IsActive DEFAULT (0),
        Notes          nvarchar(500) NULL,
        CONSTRAINT CK_ResellerThreshold_Range  CHECK (UpperBound IS NULL OR UpperBound >= LowerBound),
        CONSTRAINT CK_ResellerThreshold_Active CHECK (IsActive = 0 OR ApprovalStatus = 'Approved')
    );
    CREATE UNIQUE INDEX UX_ResellerThreshold_ActiveSort ON config.ResellerAccountThreshold (ThresholdType, SortOrder) WHERE IsActive = 1;
    CREATE UNIQUE INDEX UX_ResellerThreshold_ActiveLabel ON config.ResellerAccountThreshold (ThresholdType, BandLabel) WHERE IsActive = 1;
END
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @Seed TABLE
(
    ThresholdCode varchar(40), ThresholdType varchar(20), BandLabel nvarchar(40), LowerBound int, UpperBound int NULL,
    Unit varchar(10), SortOrder int
);
INSERT INTO @Seed VALUES
    ('STATUS_CURRENT',   'StatusBand',     N'Current',     0,  3,    'Months',  1),
    ('STATUS_OVERDUE',   'StatusBand',     N'Overdue',     4,  6,    'Months',  2),
    ('STATUS_LAPSED',    'StatusBand',     N'Lapsed',      7,  12,   'Months',  3),
    ('STATUS_INACTIVE',  'StatusBand',     N'Inactive',    13, NULL, 'Months',  4),
    ('REACTIVATION',     'Reactivation',   N'Reactivated', 7,  NULL, 'Months',  1),
    ('TREND_STABLE',     'TrendTolerance', N'Stable',      10, NULL, 'Percent', 1),
    ('TIER_A',           'ValueTier',      N'A',           0,  50,   'Percent', 1),
    ('TIER_B',           'ValueTier',      N'B',           50, 80,   'Percent', 2),
    ('TIER_C',           'ValueTier',      N'C',           80, NULL, 'Percent', 3);

BEGIN TRANSACTION;

IF EXISTS (
    SELECT 1 FROM @Seed s JOIN config.ResellerAccountThreshold t ON t.ThresholdCode = s.ThresholdCode
    WHERE EXISTS (SELECT s.ThresholdType, s.BandLabel, s.LowerBound, s.UpperBound, s.Unit, s.SortOrder, CAST('Approved' AS varchar(20)), CAST(1 AS bit)
                  EXCEPT
                  SELECT t.ThresholdType, t.BandLabel, t.LowerBound, t.UpperBound, t.Unit, t.SortOrder, t.ApprovalStatus, t.IsActive))
    THROW 50090, N'CONFLICT: config.ResellerAccountThreshold already holds a different row for a seed code. Nothing was changed.', 1;

INSERT INTO config.ResellerAccountThreshold (ThresholdCode, ThresholdType, BandLabel, LowerBound, UpperBound, Unit, SortOrder, ApprovalStatus, IsActive, Notes)
SELECT s.ThresholdCode, s.ThresholdType, s.BandLabel, s.LowerBound, s.UpperBound, s.Unit, s.SortOrder, 'Approved', 1,
       N'Approved 2026-12-12 (Step 29.2 Reseller & Sales Force design). See the script header for bound semantics.'
FROM @Seed s
WHERE NOT EXISTS (SELECT 1 FROM config.ResellerAccountThreshold t WHERE t.ThresholdCode = s.ThresholdCode);

DECLARE @Inserted int = @@ROWCOUNT;
COMMIT TRANSACTION;

PRINT CONCAT('83_create_reseller_threshold: rows inserted ', @Inserted);
GO
