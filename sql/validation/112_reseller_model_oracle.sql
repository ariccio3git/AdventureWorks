/*
  112_reseller_model_oracle.sql
  Independent oracle for the Step 29.3 Reseller & Sales Force measures. Compared with the model by
  dax/validation/run_reseller_model_checks.ps1. Output: one "Key|Value" line per expected value (empty = blank).
  INDEPENDENCE  Reads only the original warehouse tables (AdventureWorksDW2025.dbo.FactResellerSales, FactSalesQuota,
           DimEmployee, DimReseller, DimSalesTerritory, DimDate). Does not use the reporting views or config tables.
           Rules are literals from metrics.md section 10 and specs/reseller-sales-force.md section 5:
             windows   literal CY / PY dates per case (fiscal year from 1 July; PY = same window a year earlier)
             quota     quarter = DimDate quarter of the source quota date + 7 days; complete = start >= window start and
                       quarter end <= window end; eligible sales = the employee's sales inside the quota quarter;
                       prior-year values blank when the PY window holds a different number of complete quota quarters
                       than the CY window in the same scope; CY values blank without a complete quarter
             flows     active = any order line in the window; new = first order (any employee) >= window start;
                       reactivated = returning, and the first window order (date, order number) is 7 or more calendar
                       months after the account's previous order (any employee)
             bridge    population = accounts with an order line in CY or PY; precedence New, Lost Activity, Reactivated,
                       Growing, Declining, Unchanged; contribution CY - PY
             snapshot  status 0-3 / 4-6 / 7-12 / 13+ months since the last order month; trend first match New, No activity,
                       Lost activity, Resumed, Growing (> +10%), Declining (< -10%), Stable; tiers A < 50%, B < 80% of positive
                       T12M sales held by higher-ranked accounts (ties by key), else C, 'No sales' when T12M <= 0; owner =
                       employee on the latest order on or before the month-end (highest order number on that date)
           Model keys: Customer Key = ResellerKey x 2 + 1; Employee Key = DimEmployee.EmployeeKey.
  CONTEXT  Any database; SELECT only, three-part names. Creates temp tables only.
*/
SET NOCOUNT ON;

-- ---- Source rows ---------------------------------------------------------------------------------
SELECT CAST(f.ResellerKey AS bigint) * 2 + 1 AS Ek, f.SalesOrderNumber AS Son, CAST(f.OrderDate AS date) AS D, f.EmployeeKey AS Emp,
       t.SalesTerritoryCountry AS Country, r.BusinessType AS Bt,
       CAST(f.SalesAmount AS decimal(19,4)) AS S, CAST(f.SalesAmount AS decimal(19,4)) - CAST(f.TotalProductCost AS decimal(19,4)) AS Gp
INTO #l
FROM AdventureWorksDW2025.dbo.FactResellerSales AS f
JOIN AdventureWorksDW2025.dbo.DimSalesTerritory AS t ON t.SalesTerritoryKey = f.SalesTerritoryKey
JOIN AdventureWorksDW2025.dbo.DimReseller AS r ON r.ResellerKey = f.ResellerKey;

SELECT Ek, Son, D, MIN(Emp) AS Emp, MIN(Country) AS Country, MIN(Bt) AS Bt, SUM(S) AS S, SUM(Gp) AS Gp INTO #o FROM #l GROUP BY Ek, Son, D;
CREATE INDEX IX_o ON #o (Ek, D, Son);
SELECT o.Ek, o.Son, o.D,
       (SELECT TOP (1) p.D FROM #o p WHERE p.Ek = o.Ek AND (p.D < o.D OR (p.D = o.D AND p.Son < o.Son)) ORDER BY p.D DESC, p.Son DESC) AS PrevD
INTO #prev FROM #o o;
SELECT Ek, MIN(D) AS FirstD INTO #first FROM #o GROUP BY Ek;

-- Employees and sales groups (own title for managers, the manager's title for representatives)
SELECT e.EmployeeKey AS Emp,
       CASE WHEN x.T LIKE N'North American%' THEN 'North American' WHEN x.T LIKE N'European%' THEN 'European' WHEN x.T LIKE N'Pacific%' THEN 'Pacific' END AS Grp
INTO #e
FROM AdventureWorksDW2025.dbo.DimEmployee e
LEFT JOIN AdventureWorksDW2025.dbo.DimEmployee m ON m.EmployeeKey = e.ParentEmployeeKey
CROSS APPLY (SELECT CASE WHEN e.Title LIKE N'%Sales Manager' THEN e.Title ELSE m.Title END AS T) x
WHERE e.EmployeeKey IN (SELECT EmployeeKey FROM AdventureWorksDW2025.dbo.FactSalesQuota UNION SELECT EmployeeKey FROM AdventureWorksDW2025.dbo.FactResellerSales);

SELECT q.EmployeeKey AS Emp, DATEFROMPARTS(d.CalendarYear, d.CalendarQuarter * 3 - 2, 1) AS Qs, CAST(q.SalesAmountQuota AS decimal(19,4)) AS Quota
INTO #q FROM AdventureWorksDW2025.dbo.FactSalesQuota q JOIN AdventureWorksDW2025.dbo.DimDate d ON d.FullDateAlternateKey = DATEADD(DAY, 7, CAST(q.[Date] AS date));

CREATE TABLE #out (K varchar(200), V varchar(60));

-- ---- Cases ---------------------------------------------------------------------------------------
CREATE TABLE #c (CaseKey varchar(40), AsOf date, CyS date, CyE date, PyS date, PyE date, EmpDetail bit);
INSERT #c VALUES
 ('2013-11-30|Fiscal|YTD',    '2013-11-30','2013-07-01','2013-11-30','2012-07-01','2012-11-30', 1),
 ('2013-11-30|Calendar|R12M', '2013-11-30','2012-12-01','2013-11-30','2011-12-01','2012-11-30', 0),
 ('2013-11-30|Calendar|QTD',  '2013-11-30','2013-10-01','2013-11-30','2012-10-01','2012-11-30', 0),
 ('2013-11-30|Calendar|MTD',  '2013-11-30','2013-11-01','2013-11-30','2012-11-01','2012-11-30', 0),
 ('2013-09-30|Calendar|QTD',  '2013-09-30','2013-07-01','2013-09-30','2012-07-01','2012-09-30', 0),
 ('2012-12-31|Fiscal|YTD',    '2012-12-31','2012-07-01','2012-12-31','2011-07-01','2011-12-31', 0),
 ('2012-03-31|Calendar|R12M', '2012-03-31','2011-04-01','2012-03-31','2010-04-01','2011-03-31', 1),
 ('2011-12-31|Calendar|YTD',  '2011-12-31','2011-01-01','2011-12-31','2010-01-01','2010-12-31', 0);
SELECT CaseKey, 'CY' AS Side, CyS AS S, CyE AS E INTO #w FROM #c UNION ALL SELECT CaseKey, 'PY', PyS, PyE FROM #c;
INSERT #out SELECT 'WIN|' + CaseKey + '|' + Side + '|Start', CONVERT(varchar(10), S, 23) FROM #w;
INSERT #out SELECT 'WIN|' + CaseKey + '|' + Side + '|End', CONVERT(varchar(10), E, 23) FROM #w;

-- ---- Quota ---------------------------------------------------------------------------------------
-- Quota scopes: All, Group:<name>, Emp:<key> (employees only for cases with EmpDetail = 1)
SELECT c.CaseKey, s.Scope, s.Emp INTO #qs
FROM #c c CROSS APPLY (
    SELECT 'All' AS Scope, Emp FROM #e
    UNION ALL SELECT 'Group:' + Grp, Emp FROM #e WHERE Grp IS NOT NULL
    UNION ALL SELECT 'Emp:' + CAST(Emp AS varchar(10)), Emp FROM #e WHERE c.EmpDetail = 1) s;
SELECT DISTINCT CaseKey, Scope INTO #qsc FROM #qs;

SELECT w.CaseKey, w.Side, s.Scope, q.Emp, q.Qs, q.Quota,
       ISNULL((SELECT SUM(l.S) FROM #l l WHERE l.Emp = q.Emp AND l.D BETWEEN q.Qs AND EOMONTH(q.Qs, 2)), 0) AS Elig
INTO #qw
FROM #w w JOIN #q q ON q.Qs >= w.S AND EOMONTH(q.Qs, 2) <= w.E
JOIN #qs s ON s.CaseKey = w.CaseKey AND s.Emp = q.Emp;

SELECT x.CaseKey, x.Scope, x.Side, a.N, a.Quota, a.Elig, cy.N AS CyN
INTO #qa
FROM (SELECT c.CaseKey, c.Scope, sd.Side FROM #qsc c CROSS JOIN (VALUES ('CY'), ('PY')) sd(Side)) x
OUTER APPLY (SELECT COUNT(DISTINCT Qs) AS N, SUM(Quota) AS Quota, SUM(Elig) AS Elig FROM #qw r WHERE r.CaseKey = x.CaseKey AND r.Scope = x.Scope AND r.Side = x.Side) a
OUTER APPLY (SELECT COUNT(DISTINCT Qs) AS N FROM #qw r WHERE r.CaseKey = x.CaseKey AND r.Scope = x.Scope AND r.Side = 'CY') cy;
-- Valid = has complete quarters, and (CY, or PY with the same quarter count as CY)
UPDATE #qa SET Quota = NULL, Elig = NULL WHERE N = 0 OR (Side = 'PY' AND N <> CyN);
INSERT #out SELECT 'QUOTA|' + CaseKey + '|' + Scope + '|' + Side + '|Sales Quota', ISNULL(CONVERT(varchar(60), Quota), '') FROM #qa;
INSERT #out SELECT 'QUOTA|' + CaseKey + '|' + Scope + '|' + Side + '|Quota-Eligible Sales', ISNULL(CONVERT(varchar(60), Elig), '') FROM #qa;
INSERT #out SELECT 'QUOTA|' + CaseKey + '|' + Scope + '|' + Side + '|Quota Attainment %', ISNULL(CONVERT(varchar(60), CAST(Elig AS float) / CAST(Quota AS float), 3), '') FROM #qa;
INSERT #out SELECT 'QUOTA|' + CaseKey + '|' + Scope + '|' + Side + '|Quota Variance', ISNULL(CONVERT(varchar(60), Elig - Quota), '') FROM #qa;
-- Complete quarters and quarters meeting quota (CY window; blank when the scope has no quota at all)
INSERT #out SELECT 'QUOTA|' + c.CaseKey + '|' + c.Scope + '|CY|Complete Quota Quarters',
       CASE WHEN EXISTS (SELECT 1 FROM #q q JOIN #qs s ON s.Emp = q.Emp WHERE s.CaseKey = c.CaseKey AND s.Scope = c.Scope)
            THEN CONVERT(varchar(10), (SELECT COUNT(DISTINCT Qs) FROM #qw r WHERE r.CaseKey = c.CaseKey AND r.Scope = c.Scope AND r.Side = 'CY')) ELSE '' END
FROM #qsc c;
INSERT #out SELECT 'QUOTA|' + c.CaseKey + '|' + c.Scope + '|CY|Quarters Meeting Quota',
       CASE WHEN EXISTS (SELECT 1 FROM #q q JOIN #qs s ON s.Emp = q.Emp WHERE s.CaseKey = c.CaseKey AND s.Scope = c.Scope)
            THEN CONVERT(varchar(10), (SELECT COUNT(*) FROM (SELECT Qs FROM #qw r WHERE r.CaseKey = c.CaseKey AND r.Scope = c.Scope AND r.Side = 'CY'
                                                              GROUP BY Qs HAVING SUM(Elig) >= SUM(Quota)) m)) ELSE '' END
FROM #qsc c;

-- Quarter chart: full quota and sales to date per quota quarter (As Of 2013-11-30, and 2013-10-15 for the zero-sales case)
CREATE TABLE #qa2 (AsOf date);
INSERT #qa2 VALUES ('2013-11-30'), ('2013-10-15');
SELECT a.AsOf, q.Qs, q.Quota,
       ISNULL((SELECT SUM(l.S) FROM #l l WHERE l.Emp = q.Emp AND l.D BETWEEN q.Qs AND CASE WHEN EOMONTH(q.Qs, 2) < a.AsOf THEN EOMONTH(q.Qs, 2) ELSE a.AsOf END), 0) AS Elig
INTO #qtr
FROM #qa2 a JOIN #q q ON q.Qs <= a.AsOf AND q.Qs >= CASE WHEN a.AsOf = '2013-11-30' THEN '2012-01-01' ELSE '2013-10-01' END;
INSERT #out
SELECT 'QTR|' + CONVERT(varchar(10), r.AsOf, 23) + '|' + CONVERT(varchar(10), r.Qs, 23) + '|' + m.M,
       CASE m.M WHEN 'Quarterly Quota' THEN CONVERT(varchar(60), SUM(r.Quota))
                WHEN 'Quarterly Quota-Eligible Sales' THEN CONVERT(varchar(60), SUM(r.Elig))
                WHEN 'Quota Quarter Status' THEN CASE WHEN EOMONTH(r.Qs, 2) <= r.AsOf THEN 'Complete'
                     ELSE 'In progress: ' + CAST(DATEDIFF(MONTH, r.Qs, r.AsOf) + CASE WHEN r.AsOf = EOMONTH(r.AsOf) THEN 1 ELSE 0 END AS varchar(2)) + ' of 3 months' END END
FROM #qtr r CROSS JOIN (VALUES ('Quarterly Quota'), ('Quarterly Quota-Eligible Sales'), ('Quota Quarter Status')) m(M)
GROUP BY r.AsOf, r.Qs, m.M;

-- ---- Account scopes for flows and bridge ---------------------------------------------------------
SELECT CAST('All' AS varchar(40)) AS Scope, l.* INTO #ls FROM #l l;
INSERT #ls SELECT 'Country:United States', l.* FROM #l l WHERE l.Country = N'United States';
INSERT #ls SELECT 'Bt:Warehouse', l.* FROM #l l WHERE l.Bt = N'Warehouse';
INSERT #ls SELECT 'Group:European', l.* FROM #l l JOIN #e e ON e.Emp = l.Emp WHERE e.Grp = 'European';
INSERT #ls SELECT 'Emp:283', l.* FROM #l l WHERE l.Emp = 283;
CREATE INDEX IX_ls ON #ls (Scope, Ek, D);
SELECT DISTINCT Scope INTO #scopes FROM #ls;

-- Per case, side, scope, account: lines, sales, first window order of the scope
SELECT w.CaseKey, w.Side, s.Scope, a.Ek, a.N, a.S, f.FirstD,
       (SELECT TOP (1) CASE WHEN p.PrevD IS NOT NULL AND (YEAR(p.D) - YEAR(p.PrevD)) * 12 + MONTH(p.D) - MONTH(p.PrevD) >= 7 THEN 1 ELSE 0 END
        FROM #ls x JOIN #prev p ON p.Son = x.Son
        WHERE x.Scope = s.Scope AND x.Ek = a.Ek AND x.D BETWEEN w.S AND w.E ORDER BY x.D, x.Son) AS React
INTO #acc
FROM #w w CROSS JOIN #scopes s
CROSS APPLY (SELECT Ek, COUNT(*) AS N, SUM(S) AS S FROM #ls x WHERE x.Scope = s.Scope AND x.D BETWEEN w.S AND w.E GROUP BY Ek) a
JOIN #first f ON f.Ek = a.Ek;

-- Flows (blank when no active account)
INSERT #out
SELECT 'FLOW|' + w.CaseKey + '|' + s.Scope + '|' + w.Side + '|' + m.M,
       CASE WHEN NOT EXISTS (SELECT 1 FROM #acc a WHERE a.CaseKey = w.CaseKey AND a.Side = w.Side AND a.Scope = s.Scope) THEN ''
            ELSE CONVERT(varchar(20), (SELECT COUNT(*) FROM #acc a JOIN #c c ON c.CaseKey = a.CaseKey
                   WHERE a.CaseKey = w.CaseKey AND a.Side = w.Side AND a.Scope = s.Scope
                     AND CASE m.M WHEN 'Active Resellers' THEN 1
                                  WHEN 'New Accounts' THEN CASE WHEN a.FirstD >= w.S THEN 1 ELSE 0 END
                                  WHEN 'Returning Accounts' THEN CASE WHEN a.FirstD < w.S THEN 1 ELSE 0 END
                                  WHEN 'Reactivated Accounts' THEN CASE WHEN a.FirstD < w.S AND a.React = 1 THEN 1 ELSE 0 END END = 1)) END
FROM #w w CROSS JOIN #scopes s
CROSS JOIN (VALUES ('Active Resellers'), ('New Accounts'), ('Returning Accounts'), ('Reactivated Accounts')) m(M);

-- Accounts served and Net Sales per Account by quota scope (default case, CY)
INSERT #out
SELECT 'ACC|' + c.CaseKey + '|' + s.Scope + '|' + m.M,
       CASE WHEN x.N = 0 THEN '' WHEN m.M = 'Active Resellers' THEN CONVERT(varchar(20), x.N) ELSE CONVERT(varchar(60), CAST(x.S AS float) / x.N, 3) END
FROM #c c JOIN #qsc s ON s.CaseKey = c.CaseKey
CROSS APPLY (SELECT COUNT(DISTINCT l.Ek) AS N, SUM(l.S) AS S FROM #l l JOIN #qs q ON q.CaseKey = c.CaseKey AND q.Scope = s.Scope AND q.Emp = l.Emp
             WHERE l.D BETWEEN c.CyS AND c.CyE) x
CROSS JOIN (VALUES ('Active Resellers'), ('Net Sales per Account CY')) m(M)
WHERE c.EmpDetail = 1 AND c.CaseKey = '2013-11-30|Fiscal|YTD';

-- ---- Bridge --------------------------------------------------------------------------------------
SELECT c.CaseKey, s.Scope, k.Ek,
       ISNULL(cy.S, 0) AS Cy, ISNULL(py.S, 0) AS Py, ISNULL(cy.N, 0) AS CyN, ISNULL(py.N, 0) AS PyN, f.FirstD, cy.React,
       CASE WHEN f.FirstD >= c.CyS THEN 1 WHEN ISNULL(cy.N, 0) = 0 THEN 2 WHEN cy.React = 1 THEN 3
            WHEN ISNULL(cy.S, 0) > ISNULL(py.S, 0) THEN 4 WHEN ISNULL(cy.S, 0) < ISNULL(py.S, 0) THEN 5 ELSE 6 END AS Cls
INTO #br
FROM #c c CROSS JOIN #scopes s
CROSS APPLY (SELECT DISTINCT a.Ek FROM #acc a WHERE a.CaseKey = c.CaseKey AND a.Scope = s.Scope) k
JOIN #first f ON f.Ek = k.Ek
LEFT JOIN #acc cy ON cy.CaseKey = c.CaseKey AND cy.Scope = s.Scope AND cy.Side = 'CY' AND cy.Ek = k.Ek
LEFT JOIN #acc py ON py.CaseKey = c.CaseKey AND py.Scope = s.Scope AND py.Side = 'PY' AND py.Ek = k.Ek;
INSERT #out
SELECT 'BRIDGE|' + c.CaseKey + '|' + s.Scope + '|' + k.Cls + '|' + m.M,
       ISNULL(CASE m.M WHEN 'Accounts' THEN CONVERT(varchar(20), NULLIF(COUNT(b.Ek), 0)) ELSE CONVERT(varchar(60), SUM(b.Cy - b.Py)) END, '')
FROM #c c CROSS JOIN #scopes s
CROSS JOIN (VALUES ('1', 'New'), ('2', 'Lost Activity'), ('3', 'Reactivated'), ('4', 'Growing'), ('5', 'Declining'), ('6', 'Unchanged')) k(Code, Cls)
CROSS JOIN (VALUES ('Accounts'), ('Value')) m(M)
LEFT JOIN #br b ON b.CaseKey = c.CaseKey AND b.Scope = s.Scope AND b.Cls = k.Code
GROUP BY c.CaseKey, s.Scope, k.Cls, m.M;
INSERT #out SELECT 'BRIDGE|' + c.CaseKey + '|' + s.Scope + '|Prior Year|Value', ISNULL(CONVERT(varchar(60), SUM(b.Py)), '')
FROM #c c CROSS JOIN #scopes s LEFT JOIN #br b ON b.CaseKey = c.CaseKey AND b.Scope = s.Scope GROUP BY c.CaseKey, s.Scope;
INSERT #out SELECT 'BRIDGE|' + c.CaseKey + '|' + s.Scope + '|Total|Value', ISNULL(CONVERT(varchar(60), SUM(b.Cy)), '')
FROM #c c CROSS JOIN #scopes s LEFT JOIN #br b ON b.CaseKey = c.CaseKey AND b.Scope = s.Scope GROUP BY c.CaseKey, s.Scope;
INSERT #out SELECT 'BRIDGE|' + c.CaseKey + '|' + s.Scope + '|Total|Accounts', ISNULL(CONVERT(varchar(20), NULLIF(COUNT(b.Ek), 0)), '')
FROM #c c CROSS JOIN #scopes s LEFT JOIN #br b ON b.CaseKey = c.CaseKey AND b.Scope = s.Scope GROUP BY c.CaseKey, s.Scope;
-- Net Sales variance of the scope, independently from lines (reconciliation anchor)
INSERT #out SELECT 'BRIDGE|' + c.CaseKey + '|' + s.Scope + '|NetSalesVariance',
       CONVERT(varchar(60), ISNULL(SUM(CASE WHEN l.D BETWEEN c.CyS AND c.CyE THEN l.S END), 0) - ISNULL(SUM(CASE WHEN l.D BETWEEN c.PyS AND c.PyE THEN l.S END), 0))
FROM #c c CROSS JOIN #scopes s LEFT JOIN #ls l ON l.Scope = s.Scope AND (l.D BETWEEN c.CyS AND c.CyE OR l.D BETWEEN c.PyS AND c.PyE)
GROUP BY c.CaseKey, s.Scope;
-- Representative moves (Emp:283 and Group:European): Lost Activity accounts with a CY order through another employee;
-- non-new accounts with CY orders here, no PY order here, but a PY order through another employee
INSERT #out
SELECT 'MOVE|' + c.CaseKey + '|' + s.Scope + '|' + m.M,
       CONVERT(varchar(20), (SELECT COUNT(*) FROM #br b WHERE b.CaseKey = c.CaseKey AND b.Scope = s.Scope AND b.FirstD < c.CyS
           AND CASE m.M WHEN 'LostElsewhere' THEN CASE WHEN b.CyN = 0 AND EXISTS (SELECT 1 FROM #l l WHERE l.Ek = b.Ek AND l.D BETWEEN c.CyS AND c.CyE) THEN 1 ELSE 0 END
                        WHEN 'MovedIn' THEN CASE WHEN b.CyN > 0 AND b.PyN = 0 AND EXISTS (SELECT 1 FROM #l l WHERE l.Ek = b.Ek AND l.D BETWEEN c.PyS AND c.PyE) THEN 1 ELSE 0 END END = 1))
FROM #c c CROSS JOIN (VALUES ('Emp:283'), ('Group:European')) s(Scope) CROSS JOIN (VALUES ('LostElsewhere'), ('MovedIn')) m(M);

-- ---- Snapshot ------------------------------------------------------------------------------------
CREATE TABLE #sd (M date);
INSERT #sd VALUES ('2013-11-30'), ('2012-11-30'), ('2012-12-31'), ('2011-12-31'), ('2011-01-31');
SELECT m.M, o.Ek, f.FirstD, lo.D AS LastD, lo.Emp AS Owner, lo.Country, lo.Bt,
       (YEAR(m.M) - YEAR(lo.D)) * 12 + MONTH(m.M) - MONTH(lo.D) AS Ms,
       SUM(CASE WHEN o.D > EOMONTH(m.M, -12) THEN o.S ELSE 0 END) AS S12,
       SUM(CASE WHEN o.D > EOMONTH(m.M, -12) THEN o.Gp ELSE 0 END) AS G12,
       SUM(CASE WHEN o.D > EOMONTH(m.M, -24) AND o.D <= EOMONTH(m.M, -12) THEN o.S ELSE 0 END) AS P12
INTO #sn
FROM #sd m JOIN #o o ON o.D <= m.M JOIN #first f ON f.Ek = o.Ek
CROSS APPLY (SELECT TOP (1) x.D, x.Emp, x.Country, x.Bt FROM #o x WHERE x.Ek = o.Ek AND x.D <= m.M ORDER BY x.D DESC, x.Son DESC) lo
GROUP BY m.M, o.Ek, f.FirstD, lo.D, lo.Emp, lo.Country, lo.Bt;
SELECT s.*,
       CASE WHEN Ms <= 3 THEN 'Current' WHEN Ms <= 6 THEN 'Overdue' WHEN Ms <= 12 THEN 'Lapsed' ELSE 'Inactive' END AS Status,
       CASE WHEN FirstD > EOMONTH(M, -12) THEN 'New' WHEN S12 <= 0 AND P12 <= 0 THEN 'No activity' WHEN S12 <= 0 THEN 'Lost activity' WHEN P12 <= 0 THEN 'Resumed'
            WHEN S12 > P12 * 1.1 THEN 'Growing' WHEN S12 < P12 * 0.9 THEN 'Declining' ELSE 'Stable' END AS Trend,
       CASE WHEN S12 <= 0 THEN 'No sales'
            WHEN (SELECT ISNULL(SUM(b.S12), 0) FROM #sn b WHERE b.M = s.M AND b.S12 > 0 AND (b.S12 > s.S12 OR (b.S12 = s.S12 AND b.Ek < s.Ek))) * 2
                 < (SELECT SUM(b.S12) FROM #sn b WHERE b.M = s.M AND b.S12 > 0) THEN 'A'
            WHEN (SELECT ISNULL(SUM(b.S12), 0) FROM #sn b WHERE b.M = s.M AND b.S12 > 0 AND (b.S12 > s.S12 OR (b.S12 = s.S12 AND b.Ek < s.Ek))) * 5
                 < (SELECT SUM(b.S12) FROM #sn b WHERE b.M = s.M AND b.S12 > 0) * 4 THEN 'B'
            ELSE 'C' END AS Tier
INTO #snc FROM #sn s;
SELECT CAST('All' AS varchar(40)) AS Scope, * INTO #sns FROM #snc;
INSERT #sns SELECT 'Country:United States', * FROM #snc WHERE Country = N'United States';
INSERT #sns SELECT 'Bt:Warehouse', * FROM #snc WHERE Bt = N'Warehouse';
INSERT #sns SELECT 'Owner:' + CAST(Owner AS varchar(10)), * FROM #snc WHERE M = '2013-11-30';
INSERT #out SELECT 'SNAP|' + CONVERT(varchar(10), M, 23) + '|' + Scope + '|Observed Accounts', CONVERT(varchar(20), COUNT(*)) FROM #sns GROUP BY M, Scope;
INSERT #out SELECT 'SNAP|' + CONVERT(varchar(10), M, 23) + '|' + Scope + '|At-Risk Accounts', CONVERT(varchar(20), SUM(CASE WHEN Status IN ('Overdue', 'Lapsed') THEN 1 ELSE 0 END)) FROM #sns GROUP BY M, Scope;
INSERT #out SELECT 'SNAP|' + CONVERT(varchar(10), M, 23) + '|' + Scope + '|Declining Accounts', CONVERT(varchar(20), SUM(CASE WHEN Trend = 'Declining' THEN 1 ELSE 0 END)) FROM #sns GROUP BY M, Scope;
INSERT #out SELECT 'SNAP|' + CONVERT(varchar(10), M, 23) + '|' + Scope + '|Account Net Sales T12M', CONVERT(varchar(60), SUM(S12)) FROM #sns GROUP BY M, Scope;
INSERT #out SELECT 'SNAP|' + CONVERT(varchar(10), M, 23) + '|' + Scope + '|Account Gross Profit T12M', CONVERT(varchar(60), SUM(G12)) FROM #sns GROUP BY M, Scope;
INSERT #out SELECT 'SNAP|' + CONVERT(varchar(10), s.M, 23) + '|' + s.Scope + '|At-Risk Accounts Year Earlier',
       CASE WHEN EOMONTH(s.M, -12) < '2011-01-31' THEN ''
            ELSE CONVERT(varchar(20), (SELECT COUNT(*) FROM #snc p WHERE p.M = EOMONTH(s.M, -12) AND p.Status IN ('Overdue', 'Lapsed')
                 AND (s.Scope = 'All' OR (s.Scope = 'Country:United States' AND p.Country = N'United States') OR (s.Scope = 'Bt:Warehouse' AND p.Bt = N'Warehouse')))) END
FROM (SELECT DISTINCT M, Scope FROM #sns WHERE Scope NOT LIKE 'Owner:%') s
WHERE EOMONTH(s.M, -12) IN (SELECT M FROM #sd) OR EOMONTH(s.M, -12) < '2011-01-31';
INSERT #out SELECT 'SNAPCAT|' + CONVERT(varchar(10), M, 23) + '|' + Scope + '|Account Status|' + Status, CONVERT(varchar(20), COUNT(*)) FROM #sns GROUP BY M, Scope, Status;
INSERT #out SELECT 'SNAPCAT|' + CONVERT(varchar(10), M, 23) + '|' + Scope + '|Account Trend|' + Trend, CONVERT(varchar(20), COUNT(*)) FROM #sns WHERE Scope NOT LIKE 'Owner:%' GROUP BY M, Scope, Trend;
INSERT #out SELECT 'SNAPCAT|' + CONVERT(varchar(10), M, 23) + '|' + Scope + '|Value Tier|' + Tier, CONVERT(varchar(20), COUNT(*)) FROM #sns WHERE Scope NOT LIKE 'Owner:%' GROUP BY M, Scope, Tier;
INSERT #out SELECT 'SNAPTIER|' + CONVERT(varchar(10), M, 23) + '|' + Scope + '|' + Tier, CONVERT(varchar(60), SUM(S12)) FROM #sns WHERE Scope NOT LIKE 'Owner:%' GROUP BY M, Scope, Tier;

-- ---- Core regression anchors (cutoff 2013-11-30, all history) -------------------------------------
INSERT #out SELECT 'CORE|Reseller Net Sales to cutoff', CONVERT(varchar(60), SUM(S)) FROM #l WHERE D <= '2013-11-30';
INSERT #out SELECT 'CORE|Reseller order lines to cutoff', CONVERT(varchar(20), COUNT(*)) FROM #l WHERE D <= '2013-11-30';
INSERT #out SELECT 'CORE|Reseller lines without employee', CONVERT(varchar(20), COUNT(*)) FROM #l WHERE Emp IS NULL;
INSERT #out SELECT 'CORE|Reseller orders with zero or negative Net Sales', CONVERT(varchar(20), COUNT(*)) FROM #o WHERE S <= 0;
INSERT #out SELECT 'CORE|Quota rows without sales in their quarter', CONVERT(varchar(20), COUNT(*)) FROM #q q
    WHERE NOT EXISTS (SELECT 1 FROM #l l WHERE l.Emp = q.Emp AND l.D BETWEEN q.Qs AND EOMONTH(q.Qs, 2));

-- ---- Flows by sales group and employee (cases with EmpDetail = 1; same rules as FLOW) --------------
SELECT w.CaseKey, w.Side, w.S, w.E, s.Scope, o.Ek INTO #fx
FROM #w w JOIN #c c ON c.CaseKey = w.CaseKey AND c.EmpDetail = 1
JOIN #qs s ON s.CaseKey = w.CaseKey AND s.Scope <> 'All'
JOIN #o o ON o.Emp = s.Emp AND o.D BETWEEN w.S AND w.E
GROUP BY w.CaseKey, w.Side, w.S, w.E, s.Scope, o.Ek;
INSERT #out
SELECT 'FLOWX|' + x.CaseKey + '|' + x.Scope + '|' + x.Side + '|' + m.M,
       CONVERT(varchar(20), SUM(CASE m.M WHEN 'Active Resellers' THEN 1
                                        WHEN 'New Accounts' THEN CASE WHEN f.FirstD >= x.S THEN 1 ELSE 0 END
                                        WHEN 'Returning Accounts' THEN CASE WHEN f.FirstD < x.S THEN 1 ELSE 0 END
                                        WHEN 'Reactivated Accounts' THEN CASE WHEN f.FirstD < x.S AND r.React = 1 THEN 1 ELSE 0 END END))
FROM #fx x JOIN #first f ON f.Ek = x.Ek
OUTER APPLY (SELECT TOP (1) CASE WHEN p.PrevD IS NOT NULL AND (YEAR(p.D) - YEAR(p.PrevD)) * 12 + MONTH(p.D) - MONTH(p.PrevD) >= 7 THEN 1 ELSE 0 END AS React
             FROM #o o JOIN #qs s ON s.CaseKey = x.CaseKey AND s.Scope = x.Scope AND s.Emp = o.Emp JOIN #prev p ON p.Son = o.Son
             WHERE o.Ek = x.Ek AND o.D BETWEEN x.S AND x.E ORDER BY o.D, o.Son) r
CROSS JOIN (VALUES ('Active Resellers'), ('New Accounts'), ('Returning Accounts'), ('Reactivated Accounts')) m(M)
GROUP BY x.CaseKey, x.Scope, x.Side, m.M;

-- ---- Core sales smoke anchors, both channels (default case 2013-11-30 Fiscal YTD; Internet and Reseller facts) ----
SELECT 'Internet' AS Ch, f.SalesOrderNumber AS Son, CAST(f.OrderDate AS date) AS D, CAST(f.SalesAmount AS decimal(19,4)) AS S,
       CAST(f.TotalProductCost AS decimal(19,4)) AS C, f.OrderQuantity AS Q
INTO #cs FROM AdventureWorksDW2025.dbo.FactInternetSales f
UNION ALL SELECT 'Reseller', f.SalesOrderNumber, CAST(f.OrderDate AS date), CAST(f.SalesAmount AS decimal(19,4)), CAST(f.TotalProductCost AS decimal(19,4)), f.OrderQuantity
FROM AdventureWorksDW2025.dbo.FactResellerSales f;
INSERT #out
SELECT 'CORE2|' + w.Side + '|' + ch.Ch + '|' + m.M, m.V
FROM #w w CROSS JOIN (VALUES ('All'), ('Internet'), ('Reseller')) ch(Ch)
CROSS APPLY (SELECT SUM(S) AS S, SUM(S - C) AS G, COUNT(DISTINCT Son) AS N, SUM(Q) AS Q FROM #cs x
             WHERE x.D BETWEEN w.S AND w.E AND (ch.Ch = 'All' OR x.Ch = ch.Ch)) a
CROSS APPLY (VALUES ('Net Sales', CONVERT(varchar(60), a.S)), ('Gross Profit', CONVERT(varchar(60), a.G)),
                    ('Orders', CONVERT(varchar(20), a.N)), ('Units Sold', CONVERT(varchar(20), a.Q))) m(M, V)
WHERE w.CaseKey = '2013-11-30|Fiscal|YTD';

SELECT K + '|' + V FROM #out ORDER BY K;
