/*
  110_reseller_foundation_validation.sql
  PURPOSE  Step 29.2 checks of the Reseller & Sales Force SQL foundation: thresholds, metric and warning rows,
           vw_Dim_Employee, vw_Fact_SalesQuota, the Employee Key on vw_Fact_Sales, the reseller columns of vw_Dim_Order
           and vw_Fact_ResellerSnapshot. Read-only (session temp tables only). Synthetic boundary cases are in
           111_reseller_boundary_tests.sh.
  INDEPENDENCE  Expected values come from the ORIGINAL AdventureWorksDW2025 tables with methods that differ from the
           views (date-dimension quarter lookup instead of date arithmetic, month-end joins instead of running windows,
           correlated sums instead of window ranking, literal approved bounds instead of config).
  CONTEXT  AdventureWorks_Reporting.
  RUN      sqlcmd -S localhost -E -C -b -I -W -s "|" -d AdventureWorks_Reporting -i sql/validation/110_reseller_foundation_validation.sql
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
DECLARE @R TABLE (Seq int IDENTITY, TestId varchar(20), [Check] nvarchar(300), Expected nvarchar(max), Actual nvarchar(max));

SELECT * INTO #Emp FROM reporting.vw_Dim_Employee;
SELECT * INTO #Quota FROM reporting.vw_Fact_SalesQuota;
SELECT * INTO #Fact FROM reporting.vw_Fact_Sales;
SELECT * INTO #DimOrder FROM reporting.vw_Dim_Order;
SELECT * INTO #Snap FROM reporting.vw_Fact_ResellerSnapshot;

-- Independent reseller order headers.
SELECT CAST(ResellerKey AS bigint) * 2 + 1 AS Ek, SalesOrderNumber AS Son, CAST(OrderDate AS date) AS D,
       MIN(EmployeeKey) AS Emp, COUNT(DISTINCT EmployeeKey) AS Emps, MIN(SalesTerritoryKey) AS Terr, COUNT(DISTINCT SalesTerritoryKey) AS Terrs,
       SUM(CAST(SalesAmount AS decimal(19,4))) AS S, SUM(CAST(SalesAmount AS decimal(19,4)) - CAST(TotalProductCost AS decimal(19,4))) AS Gp
INTO #Src FROM AdventureWorksDW2025.dbo.FactResellerSales GROUP BY ResellerKey, SalesOrderNumber, CAST(OrderDate AS date);
CREATE INDEX IX_Src ON #Src (Ek, D, Son) INCLUDE (Emp, Terr, S, Gp);

-------------------------------------------------------------------- configuration
INSERT INTO @R SELECT 'RS-CFG-01', N'Active reseller thresholds (type:label=lower-upper)', N'Reactivation:Reactivated=7-; StatusBand:Current=0-3; StatusBand:Overdue=4-6; StatusBand:Lapsed=7-12; StatusBand:Inactive=13-; TrendTolerance:Stable=10-; ValueTier:A=0-50; ValueTier:B=50-80; ValueTier:C=80-',
    STRING_AGG(CONCAT(ThresholdType, ':', BandLabel, '=', LowerBound, '-', UpperBound), '; ') WITHIN GROUP (ORDER BY ThresholdType, SortOrder)
    FROM config.ResellerAccountThreshold WHERE IsActive = 1;
INSERT INTO @R SELECT 'RS-CFG-02', N'Reseller metric rows / approved and Reseller scope', N'7 / 7',
    CONCAT(COUNT(*), ' / ', SUM(CASE WHEN ApprovalStatus = 'Approved' AND MetricChannelScope = 'Reseller' THEN 1 ELSE 0 END))
    FROM config.MetricCatalog WHERE MetricCode IN ('NEW_ACCOUNTS', 'RETURNING_ACCOUNTS', 'REACTIVATED_ACCOUNTS', 'SALES_QUOTA', 'QUOTA_ELIGIBLE_SALES', 'QUOTA_ATTAINMENT', 'QUOTA_VARIANCE');
INSERT INTO @R SELECT 'RS-CFG-03', N'Reseller warning rules active with their metrics', N'ACCOUNT_FIRST_OBSERVED=3; QUOTA_BASIS_UNCONFIRMED=3',
    (SELECT STRING_AGG(CONCAT(x.RuleCode, '=', x.N), '; ') WITHIN GROUP (ORDER BY x.RuleCode) FROM (
        SELECT r.RuleCode, COUNT(*) AS N FROM config.ComparisonRule r JOIN config.ComparisonRuleMetric m ON m.RuleCode = r.RuleCode
        WHERE r.IsActive = 1 AND r.ChannelScope = 'Reseller' AND r.RuleCode IN ('ACCOUNT_FIRST_OBSERVED', 'QUOTA_BASIS_UNCONFIRMED') GROUP BY r.RuleCode) x);

-------------------------------------------------------------------- employees and attribution
INSERT INTO @R SELECT 'RS-EMP-01', N'Rows / distinct keys / selling employees in source + N/A member',
    (SELECT CONCAT(COUNT(*) + 1, ' / ', COUNT(*) + 1) FROM (SELECT EmployeeKey FROM AdventureWorksDW2025.dbo.DimEmployee WHERE SalesPersonFlag = 1
        UNION SELECT EmployeeKey FROM AdventureWorksDW2025.dbo.FactResellerSales UNION SELECT EmployeeKey FROM AdventureWorksDW2025.dbo.FactSalesQuota) k),
    (SELECT CONCAT(COUNT(*), ' / ', COUNT(DISTINCT [Employee Key])) FROM #Emp);
INSERT INTO @R SELECT 'RS-EMP-02', N'Fact_Sales / quota Employee Keys missing from Dim_Employee', N'0 / 0',
    CONCAT((SELECT COUNT(*) FROM #Fact f WHERE NOT EXISTS (SELECT 1 FROM #Emp e WHERE e.[Employee Key] = f.[Employee Key])), ' / ',
           (SELECT COUNT(*) FROM #Quota q WHERE NOT EXISTS (SELECT 1 FROM #Emp e WHERE e.[Employee Key] = q.[Employee Key])));
INSERT INTO @R SELECT 'RS-EMP-03', N'Internet lines not -1 / Reseller lines at -1 or NULL', N'0 / 0',
    CONCAT((SELECT COUNT(*) FROM #Fact WHERE [Sales Channel Key] = 1 AND ([Employee Key] IS NULL OR [Employee Key] <> -1)), ' / ',
           (SELECT COUNT(*) FROM #Fact WHERE [Sales Channel Key] = 2 AND ([Employee Key] IS NULL OR [Employee Key] = -1)));
INSERT INTO @R SELECT 'RS-EMP-04', N'Reseller line Employee Key differs from source', N'0',
    CONVERT(nvarchar(20), (SELECT COUNT(*) FROM #Fact f JOIN AdventureWorksDW2025.dbo.FactResellerSales s
        ON f.[Sales Channel Key] = 2 AND s.SalesOrderNumber = f.[Source Sales Order Number] AND s.SalesOrderLineNumber = f.[Source Order Line Number]
        WHERE s.EmployeeKey <> f.[Employee Key]));
INSERT INTO @R SELECT 'RS-EMP-05', N'Selling employees with more than one DimEmployee version / orders with more than one employee or territory', N'0 / 0',
    CONCAT((SELECT COUNT(*) FROM (SELECT d.EmployeeNationalIDAlternateKey FROM AdventureWorksDW2025.dbo.DimEmployee d WHERE d.EmployeeNationalIDAlternateKey IN
                (SELECT x.EmployeeNationalIDAlternateKey FROM AdventureWorksDW2025.dbo.DimEmployee x JOIN #Emp e ON e.[Employee Key] = x.EmployeeKey)
                GROUP BY d.EmployeeNationalIDAlternateKey HAVING COUNT(*) > 1) v), ' / ',
           (SELECT COUNT(*) FROM #Src WHERE Emps > 1 OR Terrs > 1));
INSERT INTO @R SELECT 'RS-EMP-06', N'Employee hierarchy: managers=group; representatives unassigned', NULL,
    CONCAT((SELECT STRING_AGG(CONCAT([Employee Name], '=', [Sales Group]), ', ') FROM #Emp WHERE [Employee Role] = N'Sales Manager'),
           ' | unassigned: ', (SELECT COUNT(*) FROM #Emp WHERE [Sales Group] = N'Unassigned'));
INSERT INTO @R SELECT 'RS-EMP-07', N'Representatives without a manager group', N'0',
    CONVERT(nvarchar(20), (SELECT COUNT(*) FROM #Emp WHERE [Sales Group] = N'Unassigned'));

-------------------------------------------------------------------- sales rows and totals unchanged
INSERT INTO @R SELECT 'RS-FS-01', N'Fact_Sales per channel: rows / quantity / sales / cost equal source (Internet | Reseller)',
    CONCAT((SELECT CONCAT(COUNT(*), ' / ', SUM(CAST(OrderQuantity AS bigint)), ' / ', SUM(CAST(SalesAmount AS decimal(19,4))), ' / ', SUM(CAST(TotalProductCost AS decimal(19,4)))) FROM AdventureWorksDW2025.dbo.FactInternetSales), ' | ',
           (SELECT CONCAT(COUNT(*), ' / ', SUM(CAST(OrderQuantity AS bigint)), ' / ', SUM(CAST(SalesAmount AS decimal(19,4))), ' / ', SUM(CAST(TotalProductCost AS decimal(19,4)))) FROM AdventureWorksDW2025.dbo.FactResellerSales)),
    CONCAT((SELECT CONCAT(COUNT(*), ' / ', SUM(CAST([Order Quantity] AS bigint)), ' / ', SUM(CAST([Sales Amount] AS decimal(19,4))), ' / ', SUM(CAST([Total Product Cost] AS decimal(19,4)))) FROM #Fact WHERE [Sales Channel Key] = 1), ' | ',
           (SELECT CONCAT(COUNT(*), ' / ', SUM(CAST([Order Quantity] AS bigint)), ' / ', SUM(CAST([Sales Amount] AS decimal(19,4))), ' / ', SUM(CAST([Total Product Cost] AS decimal(19,4)))) FROM #Fact WHERE [Sales Channel Key] = 2));

-------------------------------------------------------------------- Dim_Order additions
INSERT INTO @R SELECT 'RS-ORD-01', N'Internet Order Type counts unchanged (first / within 365 / after 365) and new columns NULL', N'18484 / 5703 / 3472 / 0',
    CONCAT(SUM(CASE WHEN [Order Type Sort] = 1 THEN 1 ELSE 0 END), ' / ', SUM(CASE WHEN [Order Type Sort] = 2 THEN 1 ELSE 0 END), ' / ', SUM(CASE WHEN [Order Type Sort] = 3 THEN 1 ELSE 0 END), ' / ',
           SUM(CASE WHEN [Is Reactivation Order] IS NOT NULL OR [Months Since Prior Order] IS NOT NULL THEN 1 ELSE 0 END))
    FROM #DimOrder WHERE [Sales Channel Key] = 1;
-- Independent: month gap from the latest earlier order (date then order number), correlated.
SELECT a.Son, a.Ek, a.D,
       (SELECT TOP (1) (YEAR(a.D) - YEAR(b.D)) * 12 + MONTH(a.D) - MONTH(b.D) FROM #Src b
        WHERE b.Ek = a.Ek AND (b.D < a.D OR (b.D = a.D AND b.Son < a.Son)) ORDER BY b.D DESC, b.Son DESC) AS Gap
INTO #Gap FROM #Src a;
INSERT INTO @R SELECT 'RS-ORD-02', N'Reseller month gap / reactivation flag mismatches (rows compared)', CONCAT('0 / 0 (', (SELECT COUNT(*) FROM #Src), ')'),
    CONCAT(SUM(CASE WHEN ISNULL(o.[Months Since Prior Order], -1) <> ISNULL(g.Gap, -1) THEN 1 ELSE 0 END), ' / ',
           SUM(CASE WHEN o.[Is Reactivation Order] <> CASE WHEN g.Gap > 6 THEN 1 ELSE 0 END THEN 1 ELSE 0 END), ' (', COUNT(*), ')')
    FROM #Gap g JOIN #DimOrder o ON o.[Sales Channel Key] = 2 AND o.[Source Sales Order Number] = g.Son;
INSERT INTO @R SELECT 'RS-ORD-03', N'Reseller month gaps observed: 6 months / 7 months / reactivation orders / distinct resellers reactivated', NULL,
    CONCAT(SUM(CASE WHEN [Months Since Prior Order] = 6 THEN 1 ELSE 0 END), ' / ', SUM(CASE WHEN [Months Since Prior Order] = 7 THEN 1 ELSE 0 END), ' / ',
           SUM(CASE WHEN [Is Reactivation Order] = 1 THEN 1 ELSE 0 END), ' / ', COUNT(DISTINCT CASE WHEN [Is Reactivation Order] = 1 THEN [Customer Key] END))
    FROM #DimOrder WHERE [Sales Channel Key] = 2;

-------------------------------------------------------------------- quota
INSERT INTO @R SELECT 'RS-QTA-01', N'Rows / total quota equal source; duplicate (employee, quarter)',
    (SELECT CONCAT(COUNT(*), ' / ', SUM(CAST(SalesAmountQuota AS decimal(19,4))), ' / 0') FROM AdventureWorksDW2025.dbo.FactSalesQuota),
    (SELECT CONCAT(COUNT(*), ' / ', SUM([Sales Amount Quota]), ' / ', COUNT(*) - COUNT(DISTINCT CONCAT([Employee Key], '|', [Quota Quarter Start]))) FROM #Quota);
INSERT INTO @R SELECT 'RS-QTA-02', N'Quarters / contiguous / first / last / non-quarter-starts', N'12 / 12 / 2011-01-01 / 2013-10-01 / 0',
    CONCAT(COUNT(DISTINCT [Quota Quarter Start]), ' / ', DATEDIFF(QUARTER, MIN([Quota Quarter Start]), MAX([Quota Quarter Start])) + 1, ' / ', MIN([Quota Quarter Start]), ' / ', MAX([Quota Quarter Start]), ' / ',
           SUM(CASE WHEN DAY([Quota Quarter Start]) <> 1 OR MONTH([Quota Quarter Start]) NOT IN (1, 4, 7, 10) THEN 1 ELSE 0 END))
    FROM #Quota;
INSERT INTO @R SELECT 'RS-QTA-03', N'Offset days min / max / beyond 7; source date and labels preserved (mismatches)', N'-4 / 0 / 0 / 0',
    CONCAT(MIN([Date Offset Days]), ' / ', MAX([Date Offset Days]), ' / ', SUM(CASE WHEN ABS([Date Offset Days]) > 7 THEN 1 ELSE 0 END), ' / ',
           (SELECT COUNT(*) FROM (SELECT EmployeeKey, DateKey, CAST([Date] AS date) AS D, CalendarYear, CalendarQuarter, CAST(SalesAmountQuota AS decimal(19,4)) AS A FROM AdventureWorksDW2025.dbo.FactSalesQuota
                EXCEPT SELECT [Employee Key], [Source Quota Date Key], [Source Quota Date], [Source Calendar Year], [Source Calendar Quarter], [Sales Amount Quota] FROM #Quota) x))
    FROM #Quota;
-- Independent normalization: DimDate quarter of the date 7 days later (different method from the view).
SELECT q.EmployeeKey, DATEFROMPARTS(d.CalendarYear, d.CalendarQuarter * 3 - 2, 1) AS Qs, CAST(q.SalesAmountQuota AS decimal(19,4)) AS Quota
INTO #ExpQ FROM AdventureWorksDW2025.dbo.FactSalesQuota q JOIN AdventureWorksDW2025.dbo.DimDate d ON d.FullDateAlternateKey = DATEADD(DAY, 7, CAST(q.[Date] AS date));
INSERT INTO @R SELECT 'RS-QTA-04', N'Employee-quarter quota rows differing from independent normalization (both directions)', N'0 / 0',
    CONCAT((SELECT COUNT(*) FROM (SELECT EmployeeKey, Qs, Quota FROM #ExpQ EXCEPT SELECT [Employee Key], [Quota Quarter Start], [Sales Amount Quota] FROM #Quota) a), ' / ',
           (SELECT COUNT(*) FROM (SELECT [Employee Key], [Quota Quarter Start], [Sales Amount Quota] FROM #Quota EXCEPT SELECT EmployeeKey, Qs, Quota FROM #ExpQ) b));

-------------------------------------------------------------------- employee-quarter reconciliation and unquoted sales
SELECT EmployeeKey, DATEFROMPARTS(YEAR(OrderDate), DATEPART(QUARTER, OrderDate) * 3 - 2, 1) AS Qs, SUM(CAST(SalesAmount AS decimal(19,4))) AS S
INTO #ExpS FROM AdventureWorksDW2025.dbo.FactResellerSales GROUP BY EmployeeKey, DATEFROMPARTS(YEAR(OrderDate), DATEPART(QUARTER, OrderDate) * 3 - 2, 1);
SELECT f.[Employee Key] AS EmployeeKey, d.[Calendar Year] AS Y, d.[Calendar Quarter Number] AS Q, SUM(f.[Sales Amount]) AS S
INTO #ViewS FROM #Fact f JOIN reporting.vw_Dim_Date d ON d.[Date] = f.[Order Date] WHERE f.[Sales Channel Key] = 2
GROUP BY f.[Employee Key], d.[Calendar Year], d.[Calendar Quarter Number];
INSERT INTO @R SELECT 'RS-REC-01', N'Employee-quarters with quota: sales and quota mismatches, views vs source', N'0',
    CONVERT(nvarchar(20), COUNT(*)) FROM #ExpQ e
    LEFT JOIN #ExpS s ON s.EmployeeKey = e.EmployeeKey AND s.Qs = e.Qs
    LEFT JOIN #Quota q ON q.[Employee Key] = e.EmployeeKey AND q.[Quota Quarter Start] = e.Qs
    LEFT JOIN #ViewS v ON v.EmployeeKey = q.[Employee Key] AND v.Y = YEAR(q.[Quota Quarter Start]) AND v.Q = DATEPART(QUARTER, q.[Quota Quarter Start])
    WHERE q.[Employee Key] IS NULL OR q.[Sales Amount Quota] <> e.Quota OR ISNULL(v.S, 0) <> ISNULL(s.S, 0);
INSERT INTO @R SELECT 'RS-REC-02', N'Quota-eligible + unquoted sales = reseller Net Sales', (SELECT CONVERT(nvarchar(40), SUM(CAST(SalesAmount AS decimal(19,4)))) FROM AdventureWorksDW2025.dbo.FactResellerSales),
    (SELECT CONVERT(nvarchar(40), CAST(SUM(v.S) AS decimal(19,4))) FROM #ViewS v);
INSERT INTO @R SELECT 'RS-REC-03', N'Sales without a matching quota by quarter (quarter=amount/employees)', NULL,
    (SELECT STRING_AGG(CONCAT(x.Qs, '=', x.S, '/', x.N), '; ') WITHIN GROUP (ORDER BY x.Qs) FROM (
        SELECT s.Qs, SUM(s.S) AS S, COUNT(*) AS N FROM #ExpS s WHERE NOT EXISTS (SELECT 1 FROM #Quota q WHERE q.[Employee Key] = s.EmployeeKey AND q.[Quota Quarter Start] = s.Qs) GROUP BY s.Qs) x);
INSERT INTO @R SELECT 'RS-REC-04', N'Attainment by complete quarter (quarter=eligible sales/quota/ratio), complete = quarter end <= cutoff', NULL,
    (SELECT STRING_AGG(CONCAT(x.Qs, '=', CAST(x.S AS decimal(19,0)), '/', CAST(x.Quota AS decimal(19,0)), '/', CAST(x.S / x.Quota AS decimal(6,3))), '; ') WITHIN GROUP (ORDER BY x.Qs) FROM (
        SELECT e.Qs, SUM(ISNULL(s.S, 0)) AS S, SUM(e.Quota) AS Quota FROM #ExpQ e LEFT JOIN #ExpS s ON s.EmployeeKey = e.EmployeeKey AND s.Qs = e.Qs
        WHERE EOMONTH(e.Qs, 2) <= @Cutoff GROUP BY e.Qs) x);

-------------------------------------------------------------------- account bridge foundation (FY2014 YTD to the cutoff vs same window a year earlier)
SELECT o.[Customer Key] AS Ek, MIN(o.[First Observed Order Date]) AS FirstD,
       SUM(CASE WHEN o.[Order Date] BETWEEN '2013-07-01' AND @Cutoff THEN 1 ELSE 0 END) AS CyN,
       SUM(CASE WHEN o.[Order Date] BETWEEN '2012-07-01' AND DATEADD(YEAR, -1, @Cutoff) THEN 1 ELSE 0 END) AS PyN
INTO #Acc FROM #DimOrder o WHERE o.[Sales Channel Key] = 2
GROUP BY o.[Customer Key]
HAVING SUM(CASE WHEN o.[Order Date] BETWEEN '2013-07-01' AND @Cutoff OR o.[Order Date] BETWEEN '2012-07-01' AND DATEADD(YEAR, -1, @Cutoff) THEN 1 ELSE 0 END) > 0;
SELECT a.Ek, a.FirstD, a.CyN, a.PyN,
       ISNULL((SELECT SUM([Sales Amount]) FROM #Fact f WHERE f.[Customer Key] = a.Ek AND f.[Order Date] BETWEEN '2013-07-01' AND @Cutoff), 0) AS Cy,
       ISNULL((SELECT SUM([Sales Amount]) FROM #Fact f WHERE f.[Customer Key] = a.Ek AND f.[Order Date] BETWEEN '2012-07-01' AND DATEADD(YEAR, -1, @Cutoff)), 0) AS Py,
       (SELECT TOP (1) o.[Is Reactivation Order] FROM #DimOrder o WHERE o.[Customer Key] = a.Ek AND o.[Order Date] BETWEEN '2013-07-01' AND @Cutoff ORDER BY o.[Order Sequence]) AS React
INTO #Bridge FROM #Acc a;
INSERT INTO @R SELECT 'RS-BRG-01', N'Bridge precedence exhaustive: class CY-PY sum equals total Net Sales variance',
    (SELECT CONVERT(nvarchar(40), SUM(CASE WHEN [Order Date] BETWEEN '2013-07-01' AND @Cutoff THEN [Sales Amount] ELSE -[Sales Amount] END)) FROM #Fact
        WHERE [Sales Channel Key] = 2 AND ([Order Date] BETWEEN '2013-07-01' AND @Cutoff OR [Order Date] BETWEEN '2012-07-01' AND DATEADD(YEAR, -1, @Cutoff))),
    (SELECT CONVERT(nvarchar(40), SUM(Cy - Py)) FROM #Bridge);
INSERT INTO @R SELECT 'RS-BRG-02', N'Bridge classes (class=accounts/CY-PY)', NULL,
    (SELECT STRING_AGG(CONCAT(x.Cls, '=', x.N, '/', CAST(x.V AS decimal(19,0))), '; ') WITHIN GROUP (ORDER BY x.Ord) FROM (
        SELECT Cls, Ord, COUNT(*) AS N, SUM(Cy - Py) AS V FROM #Bridge
        CROSS APPLY (SELECT CASE WHEN FirstD >= '2013-07-01' THEN 1 WHEN CyN = 0 THEN 2 WHEN React = 1 THEN 3 WHEN Cy > Py THEN 4 WHEN Cy < Py THEN 5 ELSE 6 END AS Ord) o
        CROSS APPLY (SELECT CHOOSE(o.Ord, 'New', 'Lost Activity', 'Reactivated', 'Growing', 'Declining', 'Unchanged') AS Cls) c
        GROUP BY Cls, Ord) x);

-------------------------------------------------------------------- snapshot: independent recomputation
SELECT DISTINCT EOMONTH(FullDateAlternateKey) AS M INTO #M FROM AdventureWorksDW2025.dbo.DimDate
WHERE FullDateAlternateKey BETWEEN '2011-01-01' AND @Cutoff AND EOMONTH(FullDateAlternateKey) <= @Cutoff;
SELECT m.M, s.Ek, COUNT(*) AS Orders, SUM(s.S) AS S, SUM(s.Gp) AS Gp, MIN(s.D) AS FirstD, MAX(s.D) AS LastD,
       SUM(CASE WHEN s.D > EOMONTH(m.M, -12) THEN 1 ELSE 0 END) AS N12,
       SUM(CASE WHEN s.D > EOMONTH(m.M, -12) THEN s.S ELSE 0 END) AS S12,
       SUM(CASE WHEN s.D > EOMONTH(m.M, -12) THEN s.Gp ELSE 0 END) AS G12,
       SUM(CASE WHEN s.D > EOMONTH(m.M, -24) AND s.D <= EOMONTH(m.M, -12) THEN s.S ELSE 0 END) AS P12
INTO #Exp FROM #M m JOIN #Src s ON s.D <= m.M GROUP BY m.M, s.Ek;
SELECT e.M, e.Ek, l.Emp, l.Terr INTO #ExpOwn FROM #Exp e
CROSS APPLY (SELECT TOP (1) s.Emp, s.Terr FROM #Src s WHERE s.Ek = e.Ek AND s.D <= e.M ORDER BY s.D DESC, s.Son DESC) l;
CREATE INDEX IX_Exp ON #Exp (M, Ek);

INSERT INTO @R SELECT 'RS-SNP-01', N'Snapshot rows (reseller x month-end) / duplicate keys',
    CONCAT((SELECT COUNT(*) FROM #Exp), ' / 0'),
    CONCAT((SELECT COUNT(*) FROM #Snap), ' / ', (SELECT COUNT(*) FROM (SELECT [Customer Key], [Snapshot Date] FROM #Snap GROUP BY [Customer Key], [Snapshot Date] HAVING COUNT(*) > 1) x));
INSERT INTO @R SELECT 'RS-SNP-02', N'Snapshot dates: count / first / last',
    (SELECT CONCAT(COUNT(*), ' / ', MIN(M), ' / ', MAX(M)) FROM #M),
    (SELECT CONCAT(COUNT(DISTINCT [Snapshot Date]), ' / ', MIN([Snapshot Date]), ' / ', MAX([Snapshot Date])) FROM #Snap);
INSERT INTO @R SELECT 'RS-SNP-03', N'At cutoff: accounts / orders / net sales to date (source)',
    (SELECT CONCAT(COUNT(DISTINCT ResellerKey), ' / ', COUNT(DISTINCT SalesOrderNumber), ' / ', SUM(CAST(SalesAmount AS decimal(19,4)))) FROM AdventureWorksDW2025.dbo.FactResellerSales WHERE CAST(OrderDate AS date) <= @Cutoff),
    (SELECT CONCAT(COUNT(*), ' / ', SUM([Orders To Date]), ' / ', SUM([Net Sales To Date])) FROM #Snap WHERE [Snapshot Date] = @Cutoff);
-- Row-level comparison both ways; expected values use only orders on or before M, so this is also the leakage test.
SELECT e.M, e.Ek, e.Orders, e.S, e.Gp, e.FirstD, e.LastD, e.N12, e.S12, e.G12, e.P12, o.Emp, o.Terr,
       (YEAR(e.M) - YEAR(e.LastD)) * 12 + MONTH(e.M) - MONTH(e.LastD) AS Ms
INTO #ExpFull FROM #Exp e JOIN #ExpOwn o ON o.M = e.M AND o.Ek = e.Ek;
INSERT INTO @R SELECT 'RS-SNP-04', N'Row differences both directions: orders, sales, profit, dates, T12M, prior T12M, months, owner, territory', N'0 / 0',
    CONCAT((SELECT COUNT(*) FROM (SELECT M, Ek, Orders, S, Gp, FirstD, LastD, N12, S12, G12, P12, Emp, Terr, Ms FROM #ExpFull
                EXCEPT SELECT [Snapshot Date], [Customer Key], [Orders To Date], [Net Sales To Date], [Gross Profit To Date], [First Observed Order Date], [Last Order Date], [Orders T12M], [Net Sales T12M], [Gross Profit T12M], [Net Sales Prior T12M], [Observed Owner Employee Key], [Sales Territory Key], [Months Since Last Order] FROM #Snap) a), ' / ',
           (SELECT COUNT(*) FROM (SELECT [Snapshot Date], [Customer Key], [Orders To Date], [Net Sales To Date], [Gross Profit To Date], [First Observed Order Date], [Last Order Date], [Orders T12M], [Net Sales T12M], [Gross Profit T12M], [Net Sales Prior T12M], [Observed Owner Employee Key], [Sales Territory Key], [Months Since Last Order] FROM #Snap
                EXCEPT SELECT M, Ek, Orders, S, Gp, FirstD, LastD, N12, S12, G12, P12, Emp, Terr, Ms FROM #ExpFull) b));
INSERT INTO @R SELECT 'RS-SNP-05', N'Status / trend mismatches vs approved literal bounds', N'0 / 0',
    CONCAT(SUM(CASE WHEN s.[Account Status] <> CASE WHEN x.Ms <= 3 THEN N'Current' WHEN x.Ms <= 6 THEN N'Overdue' WHEN x.Ms <= 12 THEN N'Lapsed' ELSE N'Inactive' END THEN 1 ELSE 0 END), ' / ',
           SUM(CASE WHEN s.[Account Trend] <> CASE WHEN x.FirstD > EOMONTH(x.M, -12) THEN N'New' WHEN x.S12 <= 0 AND x.P12 <= 0 THEN N'No activity' WHEN x.S12 <= 0 THEN N'Lost activity' WHEN x.P12 <= 0 THEN N'Resumed'
                    WHEN x.S12 > x.P12 * 1.1 THEN N'Growing' WHEN x.S12 < x.P12 * 0.9 THEN N'Declining' ELSE N'Stable' END THEN 1 ELSE 0 END))
    FROM #Snap s JOIN #ExpFull x ON x.M = s.[Snapshot Date] AND x.Ek = s.[Customer Key];
INSERT INTO @R SELECT 'RS-SNP-06', N'NULLs in any snapshot column', N'0',
    CONVERT(nvarchar(20), COUNT(*)) FROM #Snap WHERE [Observed Owner Employee Key] IS NULL OR [Sales Territory Key] IS NULL OR [Account Status] IS NULL OR [Account Status Sort] IS NULL
        OR [Account Trend] IS NULL OR [Value Tier] IS NULL OR [Value Tier Sort] IS NULL OR [Net Sales T12M] IS NULL OR [Net Sales Prior T12M] IS NULL;
INSERT INTO @R SELECT 'RS-SNP-07', N'Owner tie-break cases: account-dates with several reps; owner equals highest order number on that date (mismatches)', N'0',
    CONVERT(nvarchar(20), (SELECT COUNT(*) FROM #Snap s WHERE EXISTS (SELECT 1 FROM #Src a JOIN #Src b ON a.Ek = b.Ek AND a.D = b.D AND a.Emp <> b.Emp WHERE a.Ek = s.[Customer Key] AND a.D = s.[Last Order Date])
        AND s.[Observed Owner Employee Key] <> (SELECT TOP (1) Emp FROM #Src c WHERE c.Ek = s.[Customer Key] AND c.D = s.[Last Order Date] ORDER BY Son DESC)));
INSERT INTO @R SELECT 'RS-SNP-08', N'Snapshot rows affected by a same-date multi-rep latest order (coverage of RS-SNP-07)', NULL,
    CONVERT(nvarchar(20), (SELECT COUNT(*) FROM #Snap s WHERE EXISTS (SELECT 1 FROM #Src a JOIN #Src b ON a.Ek = b.Ek AND a.D = b.D AND a.Emp <> b.Emp WHERE a.Ek = s.[Customer Key] AND a.D = s.[Last Order Date])));
INSERT INTO @R SELECT 'RS-SNP-09', N'Boundary coverage at month-ends: rows with months since = 3 / 4 / 6 / 7 / 12 / 13', NULL,
    CONCAT(SUM(CASE WHEN [Months Since Last Order] = 3 THEN 1 ELSE 0 END), ' / ', SUM(CASE WHEN [Months Since Last Order] = 4 THEN 1 ELSE 0 END), ' / ', SUM(CASE WHEN [Months Since Last Order] = 6 THEN 1 ELSE 0 END), ' / ',
           SUM(CASE WHEN [Months Since Last Order] = 7 THEN 1 ELSE 0 END), ' / ', SUM(CASE WHEN [Months Since Last Order] = 12 THEN 1 ELSE 0 END), ' / ', SUM(CASE WHEN [Months Since Last Order] = 13 THEN 1 ELSE 0 END)) FROM #Snap;

-------------------------------------------------------------------- value tiers: independent (correlated sum of higher-ranked)
SELECT a.M, a.Ek, a.S12,
       (SELECT ISNULL(SUM(b.S12), 0) FROM #Exp b WHERE b.M = a.M AND b.S12 > 0 AND (b.S12 > a.S12 OR (b.S12 = a.S12 AND b.Ek < a.Ek))) AS Higher,
       (SELECT SUM(b.S12) FROM #Exp b WHERE b.M = a.M AND b.S12 > 0) AS Total
INTO #ExpT FROM #Exp a;
INSERT INTO @R SELECT 'RS-TIR-01', N'Value tier mismatches vs independent ranking (all snapshot dates)', N'0',
    CONVERT(nvarchar(20), COUNT(*)) FROM #ExpT t JOIN #Snap s ON s.[Snapshot Date] = t.M AND s.[Customer Key] = t.Ek
    WHERE s.[Value Tier] <> CASE WHEN t.S12 <= 0 THEN N'No sales' WHEN t.Higher * 2 < t.Total THEN N'A' WHEN t.Higher * 5 < t.Total * 4 THEN N'B' ELSE N'C' END;
INSERT INTO @R SELECT 'RS-TIR-02', N'Snapshot dates where tier A share is below 50 percent or a lower tier has more sales than a higher one', N'0',
    CONVERT(nvarchar(20), (SELECT COUNT(*) FROM (SELECT [Snapshot Date] FROM #Snap WHERE [Net Sales T12M] > 0 GROUP BY [Snapshot Date]
        HAVING SUM(CASE WHEN [Value Tier] = N'A' THEN [Net Sales T12M] ELSE 0 END) * 2 < SUM([Net Sales T12M])
            OR MIN(CASE WHEN [Value Tier] = N'A' THEN [Net Sales T12M] END) < MAX(CASE WHEN [Value Tier] = N'B' THEN [Net Sales T12M] END)
            OR MIN(CASE WHEN [Value Tier] = N'B' THEN [Net Sales T12M] END) < MAX(CASE WHEN [Value Tier] = N'C' THEN [Net Sales T12M] END)) x));

-------------------------------------------------------------------- determinism and cutoff summary
INSERT INTO @R SELECT 'RS-DET-01', N'Second evaluation of views identical (checksum)', N'equal',
    CASE WHEN (SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM #Snap) = (SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM reporting.vw_Fact_ResellerSnapshot)
          AND (SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM #Quota) = (SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM reporting.vw_Fact_SalesQuota)
         THEN N'equal' ELSE N'different' END;
INSERT INTO @R SELECT 'RS-SUM-01', N'At cutoff: status=accounts', NULL,
    (SELECT STRING_AGG(CONCAT(x.L, '=', x.N), '; ') WITHIN GROUP (ORDER BY x.S) FROM (SELECT [Account Status] L, [Account Status Sort] S, COUNT(*) N FROM #Snap WHERE [Snapshot Date] = @Cutoff GROUP BY [Account Status], [Account Status Sort]) x);
INSERT INTO @R SELECT 'RS-SUM-02', N'At cutoff: trend=accounts', NULL,
    (SELECT STRING_AGG(CONCAT(x.L, '=', x.N), '; ') WITHIN GROUP (ORDER BY x.S) FROM (SELECT [Account Trend] L, [Account Trend Sort] S, COUNT(*) N FROM #Snap WHERE [Snapshot Date] = @Cutoff GROUP BY [Account Trend], [Account Trend Sort]) x);
INSERT INTO @R SELECT 'RS-SUM-03', N'At cutoff: tier=accounts/T12M sales share %', NULL,
    (SELECT STRING_AGG(CONCAT(x.L, '=', x.N, '/', x.P), '; ') WITHIN GROUP (ORDER BY x.S) FROM (
        SELECT [Value Tier] L, [Value Tier Sort] S, COUNT(*) N, CAST(100 * SUM([Net Sales T12M]) / SUM(SUM([Net Sales T12M])) OVER () AS decimal(5,1)) P
        FROM #Snap WHERE [Snapshot Date] = @Cutoff GROUP BY [Value Tier], [Value Tier Sort]) x);

SELECT TestId, [Check], Expected, Actual,
       CASE WHEN Expected IS NULL THEN 'INFO' WHEN Actual = Expected THEN 'PASS' ELSE 'FAIL' END AS Result
FROM @R ORDER BY Seq;
GO
