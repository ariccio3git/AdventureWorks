/*
  100_customer_foundation_validation.sql
  PURPOSE  Step 28.1 checks of the Customer Analytics SQL foundation: config.CustomerThreshold, the customer metric
           catalog rows, reporting.vw_Dim_Order and reporting.vw_Fact_CustomerSnapshot. Read-only (session temp tables only).
  INDEPENDENCE  Expected values are computed from the ORIGINAL AdventureWorksDW2025 tables with methods that differ from
           the views (correlated counts instead of ROW_NUMBER/LAG, a month-end join instead of running windows, an
           arithmetic decile formula instead of NTILE, literal approved band bounds instead of config). Actual values
           come from the views and config.
  CONTEXT  AdventureWorks_Reporting.
  RUN      sqlcmd -S localhost -E -C -b -I -W -s "|" -d AdventureWorks_Reporting -i sql/validation/100_customer_foundation_validation.sql
  RESULT   PASS / FAIL where an expected value exists; INFO rows are recorded for documentation.
*/
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
IF DB_NAME() <> N'AdventureWorks_Reporting'
BEGIN
    RAISERROR(N'Run this script in AdventureWorks_Reporting (use -d). Aborting.', 16, 1);
    SET NOEXEC ON;
END
GO
DECLARE @Cutoff date = (SELECT CutoffDate FROM config.ReportingCutoff WHERE IsActive = 1);
DECLARE @R TABLE (Seq int IDENTITY, TestId varchar(20), [Check] nvarchar(200), Expected nvarchar(max), Actual nvarchar(max));

-- Materialize the views once.
SELECT * INTO #DimOrder FROM reporting.vw_Dim_Order;
SELECT * INTO #Snap FROM reporting.vw_Fact_CustomerSnapshot;

-- Independent source order headers (both channels), type-qualified entity key.
SELECT 1 AS Ch, SalesOrderNumber AS Son, CAST(CustomerKey AS bigint) * 2 AS Ek, MIN(CAST(OrderDate AS date)) AS D,
       COUNT(DISTINCT CAST(OrderDate AS date)) AS Dates, COUNT(DISTINCT CustomerKey) AS Entities,
       MIN(SalesTerritoryKey) AS Terr, COUNT(DISTINCT SalesTerritoryKey) AS Terrs,
       SUM(CAST(SalesAmount AS decimal(19,4))) AS S, SUM(CAST(SalesAmount AS decimal(19,4)) - CAST(TotalProductCost AS decimal(19,4))) AS Gp
INTO #Src FROM AdventureWorksDW2025.dbo.FactInternetSales GROUP BY SalesOrderNumber, CustomerKey;
INSERT INTO #Src
SELECT 2, SalesOrderNumber, CAST(ResellerKey AS bigint) * 2 + 1, MIN(CAST(OrderDate AS date)), COUNT(DISTINCT CAST(OrderDate AS date)), COUNT(DISTINCT ResellerKey),
       MIN(SalesTerritoryKey), COUNT(DISTINCT SalesTerritoryKey), SUM(CAST(SalesAmount AS decimal(19,4))), SUM(CAST(SalesAmount AS decimal(19,4)) - CAST(TotalProductCost AS decimal(19,4)))
FROM AdventureWorksDW2025.dbo.FactResellerSales GROUP BY SalesOrderNumber, ResellerKey;
CREATE INDEX IX_Src ON #Src (Ek, D, Son) INCLUDE (Ch, Terr);

-- Independent sequencing: correlated counts of earlier orders (date, then order number), no window functions.
SELECT a.Ch, a.Son, a.Ek, a.D,
       1 + (SELECT COUNT(*) FROM #Src b WHERE b.Ek = a.Ek AND (b.D < a.D OR (b.D = a.D AND b.Son < a.Son))) AS Seq,
       (SELECT MAX(b.D) FROM #Src b WHERE b.Ek = a.Ek AND (b.D < a.D OR (b.D = a.D AND b.Son < a.Son))) AS PriorD,
       (SELECT MIN(b.D) FROM #Src b WHERE b.Ek = a.Ek) AS FirstD
INTO #SrcSeq FROM #Src a;

-------------------------------------------------------------------- config
INSERT INTO @R SELECT 'CA-CFG-01', N'Active CustomerThreshold rows (recency / frequency / inactivity)', N'4 / 3 / 1',
    CONCAT(SUM(CASE WHEN ThresholdType = 'RecencyBand' THEN 1 ELSE 0 END), ' / ', SUM(CASE WHEN ThresholdType = 'FrequencyBand' THEN 1 ELSE 0 END), ' / ', SUM(CASE WHEN ThresholdType = 'Inactivity' THEN 1 ELSE 0 END))
    FROM config.CustomerThreshold WHERE IsActive = 1;
INSERT INTO @R SELECT 'CA-CFG-02', N'Active thresholds vs approved values', N'0-90|91-180|181-365|366+|F1-1|F2-2|F3+|I366+',
    STRING_AGG(CONCAT(CASE ThresholdType WHEN 'FrequencyBand' THEN 'F' WHEN 'Inactivity' THEN 'I' ELSE '' END, LowerBound, CASE WHEN UpperBound IS NULL THEN '+' ELSE CONCAT('-', UpperBound) END), '|')
        WITHIN GROUP (ORDER BY CASE ThresholdType WHEN 'RecencyBand' THEN 1 WHEN 'FrequencyBand' THEN 2 ELSE 3 END, SortOrder)
    FROM config.CustomerThreshold WHERE IsActive = 1;
-- Contiguity: each active band starts one after the previous band's end; first starts at 0 (days) or 1 (orders); only the last is open-ended.
INSERT INTO @R SELECT 'CA-CFG-03', N'Band gaps, overlaps or misplaced open ends', N'0',
    CONVERT(nvarchar(20), COUNT(*)) FROM (
        SELECT ThresholdType, LowerBound, UpperBound,
               LAG(UpperBound) OVER (PARTITION BY ThresholdType ORDER BY LowerBound) AS PrevUpper,
               ROW_NUMBER() OVER (PARTITION BY ThresholdType ORDER BY LowerBound) AS Rn,
               COUNT(*) OVER (PARTITION BY ThresholdType) AS N
        FROM config.CustomerThreshold WHERE IsActive = 1 AND ThresholdType IN ('RecencyBand', 'FrequencyBand')) x
    WHERE (Rn = 1 AND LowerBound <> CASE ThresholdType WHEN 'RecencyBand' THEN 0 ELSE 1 END)
       OR (Rn > 1 AND (PrevUpper IS NULL OR LowerBound <> PrevUpper + 1))
       OR (Rn = N AND UpperBound IS NOT NULL) OR (Rn < N AND UpperBound IS NULL);
INSERT INTO @R SELECT 'CA-CFG-04', N'Customer metric catalog rows (code=format/direction/unit/rel/displaced/composition/scope)',
    N'NET_SALES_PER_ACTIVE_CUSTOMER=#,0.00/Neutral/Absolute/1/0/1/Internet; NEW_CUSTOMERS=#,0/Increase/Absolute/1/0/1/Internet; ORDERS_PER_ACTIVE_CUSTOMER=#,0.00/Neutral/Absolute/1/0/1/Internet; RETURNING_CUSTOMER_SHARE=0.0%/Neutral/PercentagePoints/0/0/1/Internet; RETURNING_CUSTOMERS=#,0/Increase/Absolute/1/0/1/Internet',
    STRING_AGG(CONCAT(MetricCode, '=', FormatString, '/', FavorableDirection, '/', VarianceUnit, '/', CAST(SupportsRelativeVariance AS int), '/', CAST(IsDisplacedPostingAffected AS int), '/', CAST(IsCompositionSensitive AS int), '/', MetricChannelScope), '; ') WITHIN GROUP (ORDER BY MetricCode)
    FROM config.MetricCatalog WHERE MetricCode IN ('NEW_CUSTOMERS', 'RETURNING_CUSTOMERS', 'RETURNING_CUSTOMER_SHARE', 'ORDERS_PER_ACTIVE_CUSTOMER', 'NET_SALES_PER_ACTIVE_CUSTOMER') AND ApprovalStatus = 'Approved';
INSERT INTO @R SELECT 'CA-CFG-05', N'Total metric catalog rows (12 existing + 5 customer + 7 reseller)', N'24', CONVERT(nvarchar(20), COUNT(*)) FROM config.MetricCatalog;

-------------------------------------------------------------------- vw_Dim_Order grain and keys
INSERT INTO @R SELECT 'CA-ORD-01', N'Source orders with more than one date or entity (precondition)', N'0',
    CONVERT(nvarchar(20), (SELECT COUNT(*) FROM (SELECT Ch, Son FROM #Src GROUP BY Ch, Son HAVING COUNT(*) > 1 OR MAX(Dates) > 1) x));
INSERT INTO @R SELECT 'CA-ORD-02', N'Rows: source channel-qualified orders vs vw_Dim_Order',
    CONVERT(nvarchar(20), (SELECT COUNT(*) FROM #Src)), CONVERT(nvarchar(20), (SELECT COUNT(*) FROM #DimOrder));
INSERT INTO @R SELECT 'CA-ORD-03', N'Duplicate Order Key in vw_Dim_Order', N'0',
    CONVERT(nvarchar(20), (SELECT COUNT(*) FROM (SELECT [Order Key] FROM #DimOrder GROUP BY [Order Key] HAVING COUNT(*) > 1) x));
INSERT INTO @R SELECT 'CA-ORD-04', N'Order numbers in both channels (source)', N'0',
    CONVERT(nvarchar(20), (SELECT COUNT(*) FROM (SELECT Son FROM #Src GROUP BY Son HAVING COUNT(DISTINCT Ch) > 1) x));
INSERT INTO @R SELECT 'CA-ORD-05', N'Order Key parity wrong for channel, or key <> source number encoding', N'0',
    CONVERT(nvarchar(20), (SELECT COUNT(*) FROM #DimOrder o
        WHERE o.[Order Key] <> CAST(SUBSTRING(o.[Source Sales Order Number], 3, 5) AS int) * 2 + o.[Sales Channel Key] - 1
           OR o.[Order Key] % 2 <> o.[Sales Channel Key] - 1));
INSERT INTO @R SELECT 'CA-ORD-06', N'Fact_Sales Order Keys missing from vw_Dim_Order / Dim_Order keys without lines', N'0 / 0',
    CONCAT((SELECT COUNT(*) FROM (SELECT DISTINCT [Order Key] FROM reporting.vw_Fact_Sales) f WHERE NOT EXISTS (SELECT 1 FROM #DimOrder o WHERE o.[Order Key] = f.[Order Key])), ' / ',
           (SELECT COUNT(*) FROM #DimOrder o WHERE NOT EXISTS (SELECT 1 FROM reporting.vw_Fact_Sales f WHERE f.[Order Key] = o.[Order Key])));
INSERT INTO @R SELECT 'CA-ORD-07', N'Entity key or order date differs from source order', N'0',
    CONVERT(nvarchar(20), (SELECT COUNT(*) FROM #DimOrder o JOIN #Src s ON s.Ch = o.[Sales Channel Key] AND s.Son = o.[Source Sales Order Number]
        WHERE s.Ek <> o.[Customer Key] OR s.D <> o.[Order Date]));

-------------------------------------------------------------------- sequencing
INSERT INTO @R SELECT 'CA-SEQ-01', N'Order Sequence / Prior Order Date / First Observed Order Date mismatches vs correlated recomputation', N'0 / 0 / 0',
    CONCAT(SUM(CASE WHEN o.[Order Sequence] <> q.Seq THEN 1 ELSE 0 END), ' / ',
           SUM(CASE WHEN o.[Prior Order Date] = q.PriorD OR (o.[Prior Order Date] IS NULL AND q.PriorD IS NULL) THEN 0 ELSE 1 END), ' / ',
           SUM(CASE WHEN o.[First Observed Order Date] <> q.FirstD OR o.[First Observed Year] <> YEAR(q.FirstD) THEN 1 ELSE 0 END))
    FROM #DimOrder o JOIN #SrcSeq q ON q.Ch = o.[Sales Channel Key] AND q.Son = o.[Source Sales Order Number];
INSERT INTO @R SELECT 'CA-SEQ-02', N'First observed orders: consumers / resellers (source distinct entities)',
    CONCAT((SELECT COUNT(DISTINCT CustomerKey) FROM AdventureWorksDW2025.dbo.FactInternetSales), ' / ', (SELECT COUNT(DISTINCT ResellerKey) FROM AdventureWorksDW2025.dbo.FactResellerSales)),
    CONCAT(SUM(CASE WHEN [Is First Observed Order] = 1 AND [Sales Channel Key] = 1 THEN 1 ELSE 0 END), ' / ', SUM(CASE WHEN [Is First Observed Order] = 1 AND [Sales Channel Key] = 2 THEN 1 ELSE 0 END))
    FROM #DimOrder;
INSERT INTO @R SELECT 'CA-SEQ-03', N'Sequence gaps or duplicates per entity (max sequence = order count, distinct)', N'0',
    CONVERT(nvarchar(20), (SELECT COUNT(*) FROM (SELECT [Customer Key] FROM #DimOrder GROUP BY [Customer Key]
        HAVING MAX([Order Sequence]) <> COUNT(*) OR COUNT(DISTINCT [Order Sequence]) <> COUNT(*) OR MIN([Order Sequence]) <> 1) x));
INSERT INTO @R SELECT 'CA-SEQ-04', N'Consumer first observed date vs DimCustomer.DateFirstPurchase (mismatches)', N'0',
    CONVERT(nvarchar(20), (SELECT COUNT(*) FROM #DimOrder o JOIN AdventureWorksDW2025.dbo.DimCustomer c ON CAST(c.CustomerKey AS bigint) * 2 = o.[Customer Key]
        WHERE o.[Sales Channel Key] = 1 AND o.[First Observed Order Date] <> c.DateFirstPurchase));
INSERT INTO @R SELECT 'CA-SEQ-05', N'Same-day multi-order groups (entity, date) sequenced by order number: count / out of order', NULL,
    CONCAT((SELECT COUNT(*) FROM (SELECT [Customer Key], [Order Date] FROM #DimOrder GROUP BY [Customer Key], [Order Date] HAVING COUNT(*) > 1) x), ' / ',
           (SELECT COUNT(*) FROM #DimOrder a JOIN #DimOrder b ON a.[Customer Key] = b.[Customer Key] AND a.[Order Date] = b.[Order Date]
                AND a.[Source Sales Order Number] < b.[Source Sales Order Number] AND a.[Order Sequence] > b.[Order Sequence]));
UPDATE @R SET Expected = CONCAT(LEFT(Actual, CHARINDEX(' /', Actual) - 1), ' / 0') WHERE TestId = 'CA-SEQ-05';
INSERT INTO @R SELECT 'CA-SEQ-06', N'Order Type counts: first / repeat <=365 days / repeat >365 days (source recomputation)',
    (SELECT CONCAT(SUM(CASE WHEN Seq = 1 THEN 1 ELSE 0 END), ' / ', SUM(CASE WHEN Seq > 1 AND DATEDIFF(DAY, PriorD, D) <= 365 THEN 1 ELSE 0 END), ' / ', SUM(CASE WHEN Seq > 1 AND DATEDIFF(DAY, PriorD, D) > 365 THEN 1 ELSE 0 END)) FROM #SrcSeq),
    CONCAT(SUM(CASE WHEN [Order Type] = N'First observed order' AND [Order Type Sort] = 1 THEN 1 ELSE 0 END), ' / ',
           SUM(CASE WHEN [Order Type] = N'Repeat within 365 days' AND [Order Type Sort] = 2 THEN 1 ELSE 0 END), ' / ',
           SUM(CASE WHEN [Order Type] = N'Repeat after 365 days' AND [Order Type Sort] = 3 THEN 1 ELSE 0 END))
    FROM #DimOrder;
INSERT INTO @R SELECT 'CA-SEQ-07', N'Internet first observed customers by month: months differing from DimCustomer.DateFirstPurchase', N'0',
    CONVERT(nvarchar(20), COUNT(*)) FROM (
        SELECT EOMONTH([Order Date]) AS M, COUNT(*) AS N FROM #DimOrder WHERE [Sales Channel Key] = 1 AND [Is First Observed Order] = 1 GROUP BY EOMONTH([Order Date])
        EXCEPT
        SELECT EOMONTH(DateFirstPurchase), COUNT(*) FROM AdventureWorksDW2025.dbo.DimCustomer GROUP BY EOMONTH(DateFirstPurchase)) x;

-------------------------------------------------------------------- historical leakage: vw_Dim_Order
-- Recompute sequence and prior date with the source truncated at T; rows on or before T must be identical.
DECLARE @T TABLE (T date);
INSERT INTO @T VALUES ('2011-12-31'), ('2012-12-31'), ('2013-06-30'), (@Cutoff);
INSERT INTO @R SELECT 'CA-LEAK-01', N'Dim_Order rows on/before T differing from a recomputation on source truncated at T (4 dates)', N'0',
    CONVERT(nvarchar(20), COUNT(*)) FROM @T t
    CROSS APPLY (
        SELECT a.Ch, a.Son,
               1 + (SELECT COUNT(*) FROM #Src b WHERE b.D <= t.T AND b.Ek = a.Ek AND (b.D < a.D OR (b.D = a.D AND b.Son < a.Son))) AS Seq,
               (SELECT MIN(b.D) FROM #Src b WHERE b.D <= t.T AND b.Ek = a.Ek) AS FirstD
        FROM #Src a WHERE a.D <= t.T
        EXCEPT
        SELECT o.[Sales Channel Key], o.[Source Sales Order Number], o.[Order Sequence], o.[First Observed Order Date]
        FROM #DimOrder o WHERE o.[Order Date] <= t.T) x;
INSERT INTO @R SELECT 'CA-LEAK-02', N'Dim_Order rows whose first observed or prior date is after the order date', N'0',
    CONVERT(nvarchar(20), COUNT(*)) FROM #DimOrder WHERE [First Observed Order Date] > [Order Date] OR [Prior Order Date] > [Order Date];
INSERT INTO @R SELECT 'CA-ORD-08', N'Orders after the cutoff kept in vw_Dim_Order (Internet / Reseller): all transactions retained', NULL,
    CONCAT(SUM(CASE WHEN [Order Date] > @Cutoff AND [Sales Channel Key] = 1 THEN 1 ELSE 0 END), ' / ', SUM(CASE WHEN [Order Date] > @Cutoff AND [Sales Channel Key] = 2 THEN 1 ELSE 0 END))
    FROM #DimOrder;

-------------------------------------------------------------------- snapshot: independent recomputation
-- Month-ends from the source date dimension; every Internet order on/before each month-end (join, not windows).
SELECT DISTINCT EOMONTH(FullDateAlternateKey) AS M INTO #M FROM AdventureWorksDW2025.dbo.DimDate
WHERE FullDateAlternateKey BETWEEN '2011-01-01' AND @Cutoff AND EOMONTH(FullDateAlternateKey) <= @Cutoff;
SELECT m.M, s.Ek, COUNT(*) AS Orders, SUM(s.S) AS S, SUM(s.Gp) AS Gp, MIN(s.D) AS FirstD, MAX(s.D) AS LastD
INTO #Exp FROM #M m JOIN #Src s ON s.Ch = 1 AND s.D <= m.M GROUP BY m.M, s.Ek;
-- Territory of the latest order on or before M.
SELECT e.M, e.Ek, (SELECT TOP (1) s.Terr FROM #Src s WHERE s.Ch = 1 AND s.Ek = e.Ek AND s.D <= e.M ORDER BY s.D DESC, s.Son DESC) AS Terr INTO #ExpTerr FROM #Exp e;

INSERT INTO @R SELECT 'CA-SNP-01', N'Snapshot rows (customer x month-end, first order on or before month-end)',
    CONVERT(nvarchar(20), (SELECT COUNT(*) FROM #Exp)), CONVERT(nvarchar(20), (SELECT COUNT(*) FROM #Snap));
INSERT INTO @R SELECT 'CA-SNP-02', N'Duplicate (Customer Key, Snapshot Date)', N'0',
    CONVERT(nvarchar(20), (SELECT COUNT(*) FROM (SELECT [Customer Key], [Snapshot Date] FROM #Snap GROUP BY [Customer Key], [Snapshot Date] HAVING COUNT(*) > 1) x));
INSERT INTO @R SELECT 'CA-SNP-03', N'Snapshot dates: count / first / last / non-month-ends',
    CONCAT((SELECT COUNT(*) FROM #M), ' / ', (SELECT MIN(M) FROM #M), ' / ', (SELECT MAX(M) FROM #M), ' / 0'),
    CONCAT(COUNT(DISTINCT [Snapshot Date]), ' / ', MIN([Snapshot Date]), ' / ', MAX([Snapshot Date]), ' / ', SUM(CASE WHEN [Snapshot Date] <> EOMONTH([Snapshot Date]) THEN 1 ELSE 0 END))
    FROM #Snap;
INSERT INTO @R SELECT 'CA-SNP-04', N'Rows observed before first order / last order after snapshot / non-consumer keys / after cutoff', N'0 / 0 / 0 / 0',
    CONCAT(SUM(CASE WHEN [First Observed Order Date] > [Snapshot Date] THEN 1 ELSE 0 END), ' / ', SUM(CASE WHEN [Last Order Date] > [Snapshot Date] THEN 1 ELSE 0 END), ' / ',
           SUM(CASE WHEN [Customer Key] % 2 <> 0 THEN 1 ELSE 0 END), ' / ', SUM(CASE WHEN [Snapshot Date] > @Cutoff THEN 1 ELSE 0 END))
    FROM #Snap;
-- Full row-level comparison both ways (this is also the snapshot leakage test: expected values use only orders on/before M).
INSERT INTO @R SELECT 'CA-SNP-05', N'Row differences (both directions): orders, net sales, gross profit, first/last order, days, territory to date', N'0 / 0',
    CONCAT(
      (SELECT COUNT(*) FROM (
          SELECT e.M, e.Ek, e.Orders, e.S, e.Gp, e.FirstD, e.LastD, DATEDIFF(DAY, e.LastD, e.M) AS Rd, DATEDIFF(DAY, e.FirstD, e.M) AS Td, t.Terr
          FROM #Exp e JOIN #ExpTerr t ON t.M = e.M AND t.Ek = e.Ek
          EXCEPT
          SELECT [Snapshot Date], [Customer Key], [Orders To Date], [Net Sales To Date], [Gross Profit To Date], [First Observed Order Date], [Last Order Date],
                 [Days Since Last Order], [Days Since First Observed Order], [Sales Territory Key] FROM #Snap) x), ' / ',
      (SELECT COUNT(*) FROM (
          SELECT [Snapshot Date], [Customer Key], [Orders To Date], [Net Sales To Date], [Gross Profit To Date], [First Observed Order Date], [Last Order Date],
                 [Days Since Last Order], [Days Since First Observed Order], [Sales Territory Key] FROM #Snap
          EXCEPT
          SELECT e.M, e.Ek, e.Orders, e.S, e.Gp, e.FirstD, e.LastD, DATEDIFF(DAY, e.LastD, e.M), DATEDIFF(DAY, e.FirstD, e.M), t.Terr
          FROM #Exp e JOIN #ExpTerr t ON t.M = e.M AND t.Ek = e.Ek) x));
INSERT INTO @R SELECT 'CA-SNP-06', N'At cutoff: customers / orders / net sales / gross profit (source, orders on or before cutoff)',
    (SELECT CONCAT(COUNT(DISTINCT CustomerKey), ' / ', COUNT(DISTINCT SalesOrderNumber), ' / ', SUM(CAST(SalesAmount AS decimal(19,4))), ' / ', SUM(CAST(SalesAmount AS decimal(19,4)) - CAST(TotalProductCost AS decimal(19,4))))
     FROM AdventureWorksDW2025.dbo.FactInternetSales WHERE CAST(OrderDate AS date) <= @Cutoff),
    (SELECT CONCAT(COUNT(*), ' / ', SUM([Orders To Date]), ' / ', SUM([Net Sales To Date]), ' / ', SUM([Gross Profit To Date])) FROM #Snap WHERE [Snapshot Date] = @Cutoff);
INSERT INTO @R SELECT 'CA-SNP-07', N'Month-ends where customer count or order total differs from source', N'0',
    CONVERT(nvarchar(20), COUNT(*)) FROM (
        SELECT m.M, (SELECT COUNT(DISTINCT CustomerKey) FROM AdventureWorksDW2025.dbo.FactInternetSales WHERE CAST(OrderDate AS date) <= m.M) AS C,
               (SELECT COUNT(DISTINCT SalesOrderNumber) FROM AdventureWorksDW2025.dbo.FactInternetSales WHERE CAST(OrderDate AS date) <= m.M) AS O FROM #M m
        EXCEPT
        SELECT [Snapshot Date], COUNT(*), SUM([Orders To Date]) FROM #Snap GROUP BY [Snapshot Date]) x;
INSERT INTO @R SELECT 'CA-SNP-08', N'Band and flag mismatches vs approved literal bounds: recency / frequency / inactive / first-in-month', N'0 / 0 / 0 / 0',
    CONCAT(
      SUM(CASE WHEN [Recency Band] + '|' + CONVERT(varchar(2), [Recency Band Sort]) <> CASE WHEN [Days Since Last Order] <= 90 THEN '0-90 days|1' WHEN [Days Since Last Order] <= 180 THEN '91-180 days|2' WHEN [Days Since Last Order] <= 365 THEN '181-365 days|3' ELSE 'Over 365 days|4' END THEN 1 ELSE 0 END), ' / ',
      SUM(CASE WHEN [Frequency Band] + '|' + CONVERT(varchar(2), [Frequency Band Sort]) <> CASE WHEN [Orders To Date] = 1 THEN '1 order|1' WHEN [Orders To Date] = 2 THEN '2 orders|2' ELSE '3+ orders|3' END THEN 1 ELSE 0 END), ' / ',
      SUM(CASE WHEN [Is Inactive] <> CASE WHEN [Days Since Last Order] > 365 THEN 1 ELSE 0 END THEN 1 ELSE 0 END), ' / ',
      SUM(CASE WHEN [Is First Observed In Month] <> CASE WHEN YEAR([First Observed Order Date]) * 100 + MONTH([First Observed Order Date]) = YEAR([Snapshot Date]) * 100 + MONTH([Snapshot Date]) THEN 1 ELSE 0 END THEN 1 ELSE 0 END))
    FROM #Snap;
INSERT INTO @R SELECT 'CA-SNP-10', N'Snapshot rows with a NULL in any column', N'0',
    CONVERT(nvarchar(20), COUNT(*)) FROM #Snap
    WHERE [Sales Territory Key] IS NULL OR [First Observed Order Date] IS NULL OR [Last Order Date] IS NULL OR [Orders To Date] IS NULL
       OR [Net Sales To Date] IS NULL OR [Gross Profit To Date] IS NULL OR [Recency Band] IS NULL OR [Frequency Band] IS NULL
       OR [Is Inactive] IS NULL OR [Value Decile] IS NULL OR [Recency Band Sort] IS NULL OR [Frequency Band Sort] IS NULL;
INSERT INTO @R SELECT 'CA-SNP-09', N'Customers with more than one Internet territory (source precondition for territory carry-forward)', N'0',
    CONVERT(nvarchar(20), (SELECT COUNT(*) FROM (SELECT CustomerKey FROM AdventureWorksDW2025.dbo.FactInternetSales GROUP BY CustomerKey HAVING COUNT(DISTINCT SalesTerritoryKey) > 1) x));

-------------------------------------------------------------------- value deciles
-- Independent decile: rank r by net sales desc then key asc; NTILE semantics: the first (n % 10) groups hold one extra row.
SELECT s.[Snapshot Date] AS M, s.[Customer Key] AS Ek, s.[Value Decile] AS Dv,
       COUNT(*) OVER (PARTITION BY s.[Snapshot Date]) AS N,
       ROW_NUMBER() OVER (PARTITION BY s.[Snapshot Date] ORDER BY s.[Net Sales To Date] DESC, s.[Customer Key] ASC) AS R
INTO #Dec
FROM #Snap s;
INSERT INTO @R SELECT 'CA-DEC-01', N'Decile mismatches vs arithmetic NTILE recomputation (all snapshot dates)', N'0',
    CONVERT(nvarchar(20), COUNT(*)) FROM #Dec
    WHERE Dv <> CASE WHEN R <= (N % 10) * (N / 10 + 1) THEN (R - 1) / (N / 10 + 1) + 1
                     ELSE (N % 10) + (R - (N % 10) * (N / 10 + 1) - 1) / (N / 10) + 1 END;
INSERT INTO @R SELECT 'CA-DEC-02', N'Decile ordering violations (a lower decile number with lower net sales), all dates', N'0',
    CONVERT(nvarchar(20), COUNT(*)) FROM (
        SELECT [Snapshot Date], [Value Decile], MIN([Net Sales To Date]) AS MinS, LEAD(MAX([Net Sales To Date])) OVER (PARTITION BY [Snapshot Date] ORDER BY [Value Decile]) AS NextMax
        FROM #Snap GROUP BY [Snapshot Date], [Value Decile]) x WHERE NextMax > MinS;
INSERT INTO @R SELECT 'CA-DEC-03', N'Snapshot dates with deciles not 1..10 or sizes differing by more than 1', N'0',
    CONVERT(nvarchar(20), COUNT(*)) FROM (
        SELECT [Snapshot Date] FROM (SELECT [Snapshot Date], [Value Decile], COUNT(*) AS C FROM #Snap GROUP BY [Snapshot Date], [Value Decile]) x
        GROUP BY [Snapshot Date] HAVING COUNT(*) <> 10 OR MIN([Value Decile]) <> 1 OR MAX([Value Decile]) <> 10 OR MAX(C) - MIN(C) > 1) y;
INSERT INTO @R SELECT 'CA-DEC-04', N'Ties in net sales to date straddling a decile boundary (broken by Customer Key)', NULL,
    CONVERT(nvarchar(20), COUNT(*)) FROM (
        SELECT [Snapshot Date], [Net Sales To Date] FROM #Snap GROUP BY [Snapshot Date], [Net Sales To Date] HAVING COUNT(DISTINCT [Value Decile]) > 1) x;
INSERT INTO @R SELECT 'CA-DEC-05', N'At cutoff: decile 1 share of net sales to date (%) / decile 1 customers', NULL,
    CONCAT(CAST(100.0 * SUM(CASE WHEN [Value Decile] = 1 THEN [Net Sales To Date] END) / SUM([Net Sales To Date]) AS decimal(5,1)), ' / ', SUM(CASE WHEN [Value Decile] = 1 THEN 1 ELSE 0 END))
    FROM #Snap WHERE [Snapshot Date] = @Cutoff;

-------------------------------------------------------------------- determinism
INSERT INTO @R SELECT 'CA-DET-01', N'Second evaluation of both views identical (row checksum aggregate)', N'equal',
    CASE WHEN (SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM #DimOrder) = (SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM reporting.vw_Dim_Order)
          AND (SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM #Snap) = (SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM reporting.vw_Fact_CustomerSnapshot)
         THEN N'equal' ELSE N'different' END;

SELECT TestId, [Check], Expected, Actual,
       CASE WHEN Expected IS NULL THEN 'INFO' WHEN Actual = Expected THEN 'PASS' ELSE 'FAIL' END AS Result
FROM @R ORDER BY Seq;
GO
