/*
  80_create_customer_threshold.sql
  PURPOSE  Customer Analytics thresholds as maintained configuration (approved 2026-12-11, Step 28), read by
           reporting.vw_Dim_Order and reporting.vw_Fact_CustomerSnapshot. Bands are never hardcoded in the views.
  CONTEXT  AdventureWorks_Reporting. Depends on 02_create_schemas.sql.
  CHANGES  Creates config.CustomerThreshold if absent and inserts the approved rows if absent:
             RecencyBand    days since last order:  0-90, 91-180, 181-365, over 365
             FrequencyBand  orders to date:          1, 2, 3+
             Inactivity     no order for more than 365 days (LowerBound 366). Descriptive only: inactivity is not churn.
                            The same boundary separates "Repeat within 365 days" from "Repeat after 365 days" order types.
           Bounds are inclusive; UpperBound NULL means open-ended. Within one ThresholdType the active bands must be
           contiguous from 0 (recency) or 1 (frequency) with no gap or overlap; the views fail loudly otherwise.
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
IF OBJECT_ID(N'config.CustomerThreshold', N'U') IS NULL
BEGIN
    CREATE TABLE config.CustomerThreshold
    (
        ThresholdCode  varchar(40)   NOT NULL CONSTRAINT PK_CustomerThreshold PRIMARY KEY,
        ThresholdType  varchar(20)   NOT NULL CONSTRAINT CK_CustomerThreshold_Type CHECK (ThresholdType IN ('RecencyBand', 'FrequencyBand', 'Inactivity')),
        BandLabel      nvarchar(40)  NOT NULL,
        LowerBound     int           NOT NULL CONSTRAINT CK_CustomerThreshold_Lower CHECK (LowerBound >= 0),
        UpperBound     int           NULL,
        Unit           varchar(10)   NOT NULL CONSTRAINT CK_CustomerThreshold_Unit CHECK (Unit IN ('Days', 'Orders')),
        SortOrder      int           NOT NULL,
        ApprovalStatus varchar(20)   NOT NULL CONSTRAINT CK_CustomerThreshold_Approval CHECK (ApprovalStatus IN ('Approved', 'PendingApproval')),
        IsActive       bit           NOT NULL CONSTRAINT DF_CustomerThreshold_IsActive DEFAULT (0),
        Notes          nvarchar(500) NULL,
        CONSTRAINT CK_CustomerThreshold_Range  CHECK (UpperBound IS NULL OR UpperBound >= LowerBound),
        CONSTRAINT CK_CustomerThreshold_Active CHECK (IsActive = 0 OR ApprovalStatus = 'Approved')
    );
    CREATE UNIQUE INDEX UX_CustomerThreshold_ActiveSort ON config.CustomerThreshold (ThresholdType, SortOrder) WHERE IsActive = 1;
    CREATE UNIQUE INDEX UX_CustomerThreshold_ActiveLabel ON config.CustomerThreshold (ThresholdType, BandLabel) WHERE IsActive = 1;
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
    ('RECENCY_0_90',     'RecencyBand',   N'0-90 days',       0,   90,   'Days',   1),
    ('RECENCY_91_180',   'RecencyBand',   N'91-180 days',     91,  180,  'Days',   2),
    ('RECENCY_181_365',  'RecencyBand',   N'181-365 days',    181, 365,  'Days',   3),
    ('RECENCY_OVER_365', 'RecencyBand',   N'Over 365 days',   366, NULL, 'Days',   4),
    ('FREQUENCY_1',      'FrequencyBand', N'1 order',         1,   1,    'Orders', 1),
    ('FREQUENCY_2',      'FrequencyBand', N'2 orders',        2,   2,    'Orders', 2),
    ('FREQUENCY_3_PLUS', 'FrequencyBand', N'3+ orders',       3,   NULL, 'Orders', 3),
    ('INACTIVITY',       'Inactivity',    N'Inactive',        366, NULL, 'Days',   1);

BEGIN TRANSACTION;

IF EXISTS (
    SELECT 1 FROM @Seed s JOIN config.CustomerThreshold t ON t.ThresholdCode = s.ThresholdCode
    WHERE EXISTS (SELECT s.ThresholdType, s.BandLabel, s.LowerBound, s.UpperBound, s.Unit, s.SortOrder, CAST('Approved' AS varchar(20)), CAST(1 AS bit)
                  EXCEPT
                  SELECT t.ThresholdType, t.BandLabel, t.LowerBound, t.UpperBound, t.Unit, t.SortOrder, t.ApprovalStatus, t.IsActive))
    THROW 50080, N'CONFLICT: config.CustomerThreshold already holds a different row for a seed code. Nothing was changed.', 1;

INSERT INTO config.CustomerThreshold (ThresholdCode, ThresholdType, BandLabel, LowerBound, UpperBound, Unit, SortOrder, ApprovalStatus, IsActive, Notes)
SELECT s.ThresholdCode, s.ThresholdType, s.BandLabel, s.LowerBound, s.UpperBound, s.Unit, s.SortOrder, 'Approved', 1,
       N'Approved 2026-12-11 (Step 28 Customer Analytics design). Inclusive bounds; NULL upper bound is open-ended.'
FROM @Seed s
WHERE NOT EXISTS (SELECT 1 FROM config.CustomerThreshold t WHERE t.ThresholdCode = s.ThresholdCode);

DECLARE @Inserted int = @@ROWCOUNT;
COMMIT TRANSACTION;

PRINT CONCAT('80_create_customer_threshold: rows inserted ', @Inserted);
GO
