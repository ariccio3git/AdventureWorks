#!/usr/bin/env bash
# 111_reseller_boundary_tests.sh
# Step 29.2 boundary tests (RB-*) for cases the real data does not contain. Each test runs the QUERY BODY of the view
# scripts (and the real threshold seed scripts) against synthetic session temp tables in tempdb, so no database or
# persistent object is created and no source data is read.
# Run from the repository root:  bash sql/validation/111_reseller_boundary_tests.sh <output-dir>
set -euo pipefail
out="$1"
work="$out/boundary_work"
mkdir -p "$work"
run() { (cd "$work" && sqlcmd -S localhost -E -C -I -W -s "|" -d tempdb "$@"); }

# View query body as a statement that writes to #R, reading synthetic temp tables.
body() {
  sed -n '/^AS$/,/^GO/p' "$1" | sed -e '1s/.*/;/' -e '/^GO/d' \
    -e 's#/\*@INTO\*/#INTO \#R#' \
    -e 's/AdventureWorksDW2025\.dbo\./#/g' -e 's/reporting\.vw_Dim_Date/#Dim_Date/g' -e 's/config\./#/g'
  printf '\nGO\n'
}
# Seed scripts against temp tables (same substitution as 71_config_deployment_rehearsal.sh).
to_temp() {
  sed -e "s/OBJECT_ID(N'config\./OBJECT_ID(N'tempdb..#/g" -e 's/config\./#/g' \
      -e 's/USE \[AdventureWorks_Reporting\];/USE tempdb;/' -e "s/N'AdventureWorks_Reporting'/N'tempdb'/g" "$1"
  printf '\nGO\n'
}

setup() {
  cat <<'SQL'
SET NOCOUNT ON;
CREATE TABLE #FactResellerSales (ResellerKey int, SalesOrderNumber nvarchar(20), OrderDate datetime, EmployeeKey int, SalesTerritoryKey int, SalesAmount money, TotalProductCost money);
CREATE TABLE #FactInternetSales (CustomerKey int, SalesOrderNumber nvarchar(20), OrderDate datetime);
CREATE TABLE #Dim_Date ([Date] date, [Is Month End] bit);
WITH m AS (SELECT CAST('2009-01-01' AS date) AS d UNION ALL SELECT DATEADD(MONTH, 1, d) FROM m WHERE d < '2014-12-01')
INSERT INTO #Dim_Date SELECT EOMONTH(d), 1 FROM m OPTION (MAXRECURSION 0);
CREATE TABLE #ReportingCutoff (CutoffDate date, IsActive bit);
INSERT INTO #ReportingCutoff VALUES ('2013-12-31', 1);
CREATE TABLE #CoverageBoundary (SalesChannel varchar(10), CoverageStartDate date, IsActive bit);
INSERT INTO #CoverageBoundary VALUES ('Reseller', '2011-01-01', 1);
-- Helper: one order per row; order numbers are assigned in insertion order unless given.
CREATE TABLE #O (ResellerKey int, D date, Amount money, EmployeeKey int DEFAULT 1, Son nvarchar(20) NULL, Seq int IDENTITY);
GO
SQL
  to_temp sql/config/80_create_customer_threshold.sql
  to_temp sql/config/83_create_reseller_threshold.sql
}
load() {  # moves #O into the synthetic fact
  cat <<'SQL'
INSERT INTO #FactResellerSales
SELECT ResellerKey, COALESCE(Son, CONCAT(N'SO', 40000 + Seq)), D, EmployeeKey, 1, Amount, 0 FROM #O;
GO
SQL
}
check() {  # $1 = test id, $2 = description, $3 = expected rows (SELECT), $4 = actual rows (SELECT)
  cat <<SQL
SELECT '$1' AS TestId, '$2' AS [Check],
       CASE WHEN NOT EXISTS (SELECT * FROM ($3) e EXCEPT SELECT * FROM ($4) a)
             AND NOT EXISTS (SELECT * FROM ($4) a EXCEPT SELECT * FROM ($3) e) THEN 'PASS' ELSE 'FAIL' END AS Result;
GO
SQL
}

############ A: status bands, trend boundaries, resumed/lost/new, ownership, leakage
{
setup
cat <<'SQL'
-- Status: last order month relative to the 2013-12 snapshot
INSERT INTO #O (ResellerKey, D, Amount) VALUES
 (11,'2013-09-29',100),(12,'2013-08-29',100),(13,'2013-06-29',100),(14,'2013-05-29',100),(15,'2012-12-29',100),(16,'2012-11-29',100),(17,'2013-12-31',100);
-- Trend: prior window 2012, current window 2013
INSERT INTO #O (ResellerKey, D, Amount) VALUES
 (21,'2012-06-15',100),(21,'2013-06-15',110),   (22,'2012-06-15',100),(22,'2013-06-15',110.01),
 (23,'2012-06-15',100),(23,'2013-06-15',90),    (24,'2012-06-15',100),(24,'2013-06-15',89.99),
 (25,'2013-03-15',100),                         (26,'2012-06-15',100),
 (27,'2011-06-15',100),(27,'2013-06-15',50),    (28,'2011-06-15',100),
 (29,'2012-06-15',100),(29,'2013-06-15',-5),    (30,'2012-06-15',100),(30,'2013-06-15',0),
 (31,'2013-06-15',-5),                          (32,'2012-12-31',100),   (33,'2013-01-01',100);
-- Leakage: an order after the cutoff must never appear
INSERT INTO #O (ResellerKey, D, Amount) VALUES (34,'2013-01-15',100),(34,'2014-01-15',999);
-- Ownership: same-date orders, the higher order number wins whatever the insertion order
INSERT INTO #O (ResellerKey, D, Amount, EmployeeKey, Son) VALUES
 (41,'2013-03-31',10,4,N'SO50000'),(41,'2013-06-30',10,6,N'SO50002'),(41,'2013-06-30',10,5,N'SO50001');
GO
SQL
load
body sql/reporting/vw_Fact_ResellerSnapshot.sql
check RB-STA "Status at 0,3,4,6,7,12,13 months" \
  "SELECT * FROM (VALUES (23,0,N'Current'),(35,0,N'Current'),(23,3,N'Current'),(25,4,N'Overdue'),(27,6,N'Overdue'),(29,7,N'Lapsed'),(31,12,N'Lapsed'),(33,13,N'Inactive')) v(k,m,s) WHERE k <> 23 OR m = 3" \
  "SELECT [Customer Key], [Months Since Last Order], [Account Status] FROM #R WHERE [Snapshot Date]='2013-12-31' AND [Customer Key] IN (23,25,27,29,31,33,35)"
check RB-TRD "Trend: +10 and -10 inclusive Stable, beyond Growing/Declining, New, Resumed, Lost, No activity, zero and negative" \
  "SELECT * FROM (VALUES (43,N'Stable'),(45,N'Growing'),(47,N'Stable'),(49,N'Declining'),(51,N'New'),(53,N'Lost activity'),(55,N'Resumed'),(57,N'No activity'),(59,N'Lost activity'),(61,N'Lost activity'),(63,N'New'),(65,N'Lost activity'),(67,N'New')) v(k,t)" \
  "SELECT [Customer Key], [Account Trend] FROM #R WHERE [Snapshot Date]='2013-12-31' AND [Customer Key] BETWEEN 43 AND 67"
check RB-WIN "Prior window complete from 2012-12-31, not 2012-11-30" \
  "SELECT * FROM (VALUES (CAST('2012-11-30' AS date),CAST(0 AS bit)),(CAST('2012-12-31' AS date),CAST(1 AS bit))) v(d,f)" \
  "SELECT DISTINCT [Snapshot Date], [Is Prior Window Complete] FROM #R WHERE [Snapshot Date] IN ('2012-11-30','2012-12-31')"
check RB-LEAK "Post-cutoff order excluded and earlier snapshot unaffected by later orders" \
  "SELECT * FROM (VALUES (CAST('2013-01-31' AS date),1,CAST(100 AS decimal(19,4))),(CAST('2013-12-31' AS date),1,CAST(100 AS decimal(19,4)))) v(d,o,s)" \
  "SELECT [Snapshot Date], [Orders To Date], [Net Sales To Date] FROM #R WHERE [Customer Key]=69 AND [Snapshot Date] IN ('2013-01-31','2013-12-31')"
check RB-OWN "Observed owner: highest order number on the latest date; earlier snapshot keeps the earlier owner" \
  "SELECT * FROM (VALUES (CAST('2013-03-31' AS date),4),(CAST('2013-05-31' AS date),4),(CAST('2013-06-30' AS date),6),(CAST('2013-12-31' AS date),6)) v(d,e)" \
  "SELECT [Snapshot Date], [Observed Owner Employee Key] FROM #R WHERE [Customer Key]=83 AND [Snapshot Date] IN ('2013-03-31','2013-05-31','2013-06-30','2013-12-31')"
} > "$work/a.sql"

############ B-D: value tiers
tiers() {  # $1 = file, $2 = VALUES rows, $3 = test id, $4 = description, $5 = expected VALUES
  {
  setup
  printf "INSERT INTO #O (ResellerKey, D, Amount) VALUES %s;\nGO\n" "$2"
  load
  body sql/reporting/vw_Fact_ResellerSnapshot.sql
  check "$3" "$4" "SELECT * FROM (VALUES $5) v(k,t)" "SELECT [Customer Key], [Value Tier] FROM #R WHERE [Snapshot Date]='2013-12-31'"
  } > "$work/$1.sql"
}
tiers b "(1,'2013-06-30',40),(2,'2013-06-30',30),(3,'2013-06-30',20),(4,'2013-06-30',10)" RB-TIER1 "Crossing account takes the higher tier (40/30/20/10)" "(3,N'A'),(5,N'A'),(7,N'B'),(9,N'C')"
tiers c "(1,'2013-06-30',50),(2,'2013-06-30',30),(3,'2013-06-30',20)" RB-TIER2 "Exactly 50 and 80 percent boundaries (50/30/20)" "(3,N'A'),(5,N'B'),(7,N'C')"
tiers d "(1,'2013-06-30',25),(2,'2013-06-30',25),(3,'2013-06-30',25),(4,'2013-06-30',25),(5,'2013-06-30',0),(6,'2013-06-30',-10),(7,'2012-06-30',500)" RB-TIER3 "Ties ranked by Customer Key; zero, negative and no T12M sales are No sales" "(3,N'A'),(5,N'A'),(7,N'B'),(9,N'B'),(11,N'No sales'),(13,N'No sales'),(15,N'No sales')"

############ E: reactivation gap on Dim_Order
{
setup
cat <<'SQL'
INSERT INTO #O (ResellerKey, D, Amount) VALUES (1,'2012-01-31',1),(1,'2012-07-31',1),(1,'2013-02-28',1),(1,'2013-02-28',1),(2,'2013-01-01',1),(2,'2013-07-31',1),(2,'2014-01-01',1);
INSERT INTO #FactInternetSales VALUES (9, N'SO60000', '2011-01-01'), (9, N'SO60001', '2013-01-01');
GO
SQL
load
body sql/reporting/vw_Dim_Order.sql
check RB-REA "Gap of 6 months is not reactivation, 7 is; same-day repeat is not; Internet columns NULL" \
  "SELECT * FROM (VALUES (CAST('2012-01-31' AS date),3,CAST(NULL AS int),CAST(0 AS bit)),(CAST('2012-07-31' AS date),3,6,0),(CAST('2013-02-28' AS date),3,7,1),(CAST('2013-02-28' AS date),3,0,0),(CAST('2013-01-01' AS date),5,NULL,0),(CAST('2013-07-31' AS date),5,6,0),(CAST('2014-01-01' AS date),5,6,0),(CAST('2011-01-01' AS date),18,NULL,NULL),(CAST('2013-01-01' AS date),18,NULL,NULL)) v(d,k,m,f)" \
  "SELECT [Order Date], [Customer Key], [Months Since Prior Order], [Is Reactivation Order] FROM #R"
} > "$work/e.sql"

############ F: quota date normalization
quota() {  # $1 = file, $2 = VALUES rows (employee, date)
  {
  printf "SET NOCOUNT ON;\nCREATE TABLE #FactSalesQuota (EmployeeKey int, SalesAmountQuota money, DateKey int, CalendarYear int, CalendarQuarter int, [Date] datetime);\n"
  printf "INSERT INTO #FactSalesQuota (EmployeeKey, [Date], SalesAmountQuota) VALUES %s;\nGO\n" "$2"
  body sql/reporting/vw_Fact_SalesQuota.sql
  } > "$work/$1.sql"
}
quota f "(1,'2011-06-24',1),(2,'2011-07-08',1),(3,'2012-12-28',1)"
check RB-QTA "Offsets of -7 and +7 days map to the quarter start; -4 days maps forward" \
  "SELECT * FROM (VALUES (1,CAST('2011-07-01' AS date),-7),(2,CAST('2011-07-01' AS date),7),(3,CAST('2013-01-01' AS date),-4)) v(e,q,o)" \
  "SELECT [Employee Key], [Quota Quarter Start], [Date Offset Days] FROM #R" >> "$work/f.sql"
quota g "(1,'2011-07-09',1)"; echo "SELECT * FROM #R;" >> "$work/g.sql"
quota h "(1,'2011-07-01',1),(1,'2011-09-29',1),(1,'2011-09-28',1)"; echo "SELECT * FROM #R;" >> "$work/h.sql"

############ G: missing thresholds fail loudly
{ setup; printf "INSERT INTO #O (ResellerKey, D, Amount) VALUES (1,'2013-06-30',1);\nUPDATE #ResellerAccountThreshold SET IsActive = 0 WHERE ThresholdType = 'StatusBand' AND BandLabel = N'Current';\nGO\n"; load
  body sql/reporting/vw_Fact_ResellerSnapshot.sql; echo "SELECT * FROM #R;"; } > "$work/i.sql"
{ setup; printf "INSERT INTO #O (ResellerKey, D, Amount) VALUES (1,'2013-06-30',1);\nUPDATE #ResellerAccountThreshold SET IsActive = 0 WHERE ThresholdType = 'Reactivation';\nGO\n"; load
  body sql/reporting/vw_Dim_Order.sql; echo "SELECT * FROM #R;"; } > "$work/j.sql"

result="$out/reseller_boundary_tests.txt"
: > "$result"
for f in a b c d e f; do
  run -i "$f.sql" | grep -E '^RB-|^Msg ' >> "$result" || echo "RB-$f|script produced no result|FAIL" >> "$result"
done
expect_error() {  # $1 = test id, $2 = file, $3 = expected message fragment
  local msg; msg=$(run -b -i "$2.sql" 2>&1 || true)
  if grep -qF "$3" <<< "$msg"; then echo "$1|fails loudly: $3|PASS" >> "$result"
  else echo "$1|expected error not raised: $3|FAIL" >> "$result"; fi
}
expect_error RB-QTA-TOL g "Quota date more than 7 days from a quarter start"
expect_error RB-QTA-DUP h "Duplicate quota for employee and quarter"
expect_error RB-CFG-STA i "Status band match count 0"
expect_error RB-CFG-REA j "Missing or duplicate active Reactivation threshold"
cat "$result"
