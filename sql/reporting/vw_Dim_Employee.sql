/*
  vw_Dim_Employee.sql
  Sales employee dimension: every employee who is flagged as a salesperson, is credited on a reseller sale or holds a
  quota, plus one [Employee Key] = -1 member for Internet lines, which have no salesperson.
  [Employee Role]: Sales Manager when another selling employee reports to them, otherwise Sales Representative.
  [Sales Group]: from the manager's title ("<group> Sales Manager"); a representative takes their manager's group.
  Managers keep their own sales and quotas; nothing is rolled up in the view.
  Excluded on purpose: DimEmployee.SalesTerritoryKey (it contradicts recorded sales territories) and CurrentFlag
  (defective). Personal fields are not exposed. No selling employee has more than one DimEmployee version [V].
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
CREATE OR ALTER VIEW reporting.vw_Dim_Employee
AS
WITH SellingKeys AS
(
    SELECT EmployeeKey FROM AdventureWorksDW2025.dbo.DimEmployee WHERE SalesPersonFlag = 1
    UNION
    SELECT EmployeeKey FROM AdventureWorksDW2025.dbo.FactResellerSales
    UNION
    SELECT EmployeeKey FROM AdventureWorksDW2025.dbo.FactSalesQuota
),
Sellers AS
(
    SELECT e.EmployeeKey, e.ParentEmployeeKey, e.Title,
           LTRIM(RTRIM(CONCAT(e.FirstName, N' ', e.LastName))) AS EmployeeName
    FROM AdventureWorksDW2025.dbo.DimEmployee AS e
    INNER JOIN SellingKeys AS k ON k.EmployeeKey = e.EmployeeKey
),
Roles AS
(
    SELECT s.*,
           CASE WHEN EXISTS (SELECT 1 FROM Sellers AS r WHERE r.ParentEmployeeKey = s.EmployeeKey) THEN 1 ELSE 0 END AS IsManager
    FROM Sellers AS s
)
SELECT
    r.EmployeeKey                                                                    AS [Employee Key],
    CAST(r.EmployeeName AS nvarchar(120))                                            AS [Employee Name],
    CAST(r.Title AS nvarchar(100))                                                   AS [Job Title],
    CAST(CASE WHEN r.IsManager = 1 THEN N'Sales Manager' ELSE N'Sales Representative' END AS nvarchar(30)) AS [Employee Role],
    m.EmployeeKey                                                                    AS [Manager Employee Key],
    CAST(COALESCE(m.EmployeeName, N'Not applicable') AS nvarchar(120))               AS [Manager Name],
    CAST(COALESCE(
        CASE WHEN g.Title LIKE N'% Sales Manager' THEN LEFT(g.Title, LEN(g.Title) - LEN(N' Sales Manager')) END,
        N'Unassigned') AS nvarchar(60))                                              AS [Sales Group]
FROM Roles AS r
LEFT JOIN Sellers AS m ON m.EmployeeKey = r.ParentEmployeeKey
OUTER APPLY (SELECT CASE WHEN r.IsManager = 1 THEN r.Title ELSE m.Title END AS Title) AS g
UNION ALL
SELECT -1, N'Not applicable (Internet)', N'Not applicable', N'Not applicable', NULL, N'Not applicable', N'Not applicable';
GO
