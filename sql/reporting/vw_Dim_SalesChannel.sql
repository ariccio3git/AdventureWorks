/*
  vw_Dim_SalesChannel.sql
  Sales channel dimension: two derived rows. Keys must match vw_Fact_Sales. The model sorts Sales Channel by Sales Channel Key (no separate sort column). Sales Channel (how an order was placed) corresponds one-to-one with Customer Type (who the buyer is) in the current source, but they are different business concepts and both are retained.
  CONTEXT  AdventureWorks_Reporting. Source access: SELECT only, three-part names.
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
CREATE OR ALTER VIEW reporting.vw_Dim_SalesChannel
AS
SELECT v.[Sales Channel Key], v.[Sales Channel]
FROM (VALUES (1, N'Internet'), (2, N'Reseller')) AS v ([Sales Channel Key], [Sales Channel]);
GO
