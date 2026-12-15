# Validation Framework

How the Phase 1 solution is validated, layer by layer, and where results are recorded. Architecture is in [architecture.md](architecture.md); business rules in [metrics.md](metrics.md); source evidence in [data-discovery.md](data-discovery.md).

## Current status (2026-12-15)

The framework has five gates (§2). Report pages were then accepted page by page. "Passed" means the tests recorded for that stage passed on that date and environment; it does not mean every possible case was tested, and earlier suites were not rerun after every later change.

| Gate | Scope | Recorded status | Record |
|---|---|---|---|
| G1 | SQL reporting layer | Passed | §9.1 |
| G2 | Core semantic model | Passed | §9.2 |
| G3 | Reporting date and time intelligence | Passed: model side, then the cutoff change test (ASOF-03) and the report-side checks (ASOF-02, ASOF-04) | §9.3, §9.9, §9.10 |
| G4 | Comparability warnings | Passed | §9.5 |
| G5 | Trends, selectors, formats and organization | Model side complete; report behavior accepted with each page | §9.6–§9.9 |

| Report scope | Recorded acceptance | Record |
|---|---|---|
| Executive Overview | Final acceptance approved | §9.11 |
| Product Performance | Manual functional checks passed | §9.12–§9.15 |
| Channel & Territory Performance | Final manual validation passed | §9.19 |
| Customer Analytics | Final validation and completion | §9.25 |
| Reseller & Sales Force Analytics | Manual validation 49 of 50, the defect corrected, then final visual confirmation 10 of 10 | §9.29–§9.30 |
| Branding and visual consistency | Final visual validation 10 of 10 | §9.33 |
| Model organization and governance | Manual validation 7 of 7 | §9.38 |
| About page and navigation | Manual acceptance passed | §9.39 |
| Portfolio screenshots and final documentation | Screenshots accepted; integrity verified | §9.40 |
| Publication readiness audit, repository cleanup and licensing | Audit complete; remediation verified | §9.41–§9.42 |
| Professional identity and portfolio links | Manual validation 16 of 16; About screenshot recaptured | §9.43 |
| Final publication readiness check | No publication blocker | §9.44 |
| Public GitHub release | Released (2026-12-14); Gitleaks 0 findings at that commit | §9.45 |
| Native cards, Service remediation and final refinements | Implemented in Steps 36.3.3–36.3.9; Service acceptance reported by the report owner | §9.46–§9.53 |
| Power BI Service publication and Publish to web | Complete 2026-12-15; anonymous public validation 16 of 16 and final heatmap Service validation 7 of 7 (user-reported) | §9.53 |
| Final screenshots, documentation and GitHub synchronization (Step 36.6.1) | Screenshots recaptured; Gitleaks 0 findings over full history and the working tree; release checks recorded | §9.54 |
| Final project closure (Step 36.6.3) | Step 36 closed; portfolio launched 2026-12-15 | §9.55 |

**Not covered or still open:**
- **Security follow-up:** the report owner confirmed GitHub secret scanning shows 0 open and 0 closed alerts and "No secrets found" (2026-12-15, §9.55). That confirms alert status only; completion of GitHub's full-history scan is not independently established.
- Service and public-web behavior is covered by the report owner's manual results (§9.53), which were not re-executed or independently reproduced. The published report is a static snapshot with no scheduled refresh.
- Performance optimization is deferred, including the 11.3 s quota attainment query (§9.28).
- Three stale expectations in older DAX self-check files are deferred; they do not involve the Customer Analytics measures (§9.25).
- Two report visuals scroll in their default state, and Active Consumers has no composition warning eligibility flag; all deferred to Step 37 ([architecture.md](architecture.md) §13).
- Limitations and accepted exceptions are recorded with each result and in §10.

## 1. Principles

- **Independence:** reconcile model results against SQL on the **original warehouse tables** in `AdventureWorksDW2025`, never against the `reporting.vw_` views. Independent SQL computes its own fiscal and window logic; the only shared input is the approved cutoff.
- **Gated:** each implementation milestone has a gate (§2). A milestone does not start until the previous gate passes or its exceptions are approved.
- **Automated and reproducible:** SQL tests are read-only scripts in `sql/validation/`; DAX tests are saved queries run against the model. Each test has an ID, expected result and tolerance.
- **Evidence only:** a test is recorded as passed only with its run date, environment and output. Planned tests are never recorded as passed.
- **Exceptions:** any failed or waived check, and any best-practice finding not fixed, is recorded with its justification and approval.

**Status values:** Planned · Passed · Failed · Exception (approved deviation).

## 2. Gates

| Gate | After milestone | Required tests |
|---|---|---|
| G1 | 1. SQL reporting layer | SRC, KEY, DATE (SQL), CFG; SQL performance baseline |
| G2 | 2. Core model | MOD, BASE; refresh, folding and VertiPaq baselines |
| G3 | 3. Reporting date and time intelligence | TI, ASOF, CTX |
| G4 | 4. Comparability | CMP, NULL, FMT (status and display) |
| G5 | 5. Trends, parameters, organization | TRD, PARAM, RPT, BPA; DAX and visual performance |

## 3. SQL reporting layer tests

| ID | Check | Expected |
|---|---|---|
| SRC-01 | Row counts: `vw_Fact_Sales` by channel against each source fact | Internet 60,398; Reseller 60,855 [V] |
| SRC-02 | Sums of Order Quantity, Sales Amount, Total Product Cost by channel against source | Exact match |
| SRC-03 | Grain: channel + `SalesOrderNumber` + `SalesOrderLineNumber` unique in `vw_Fact_Sales` | 0 duplicates |
| SRC-04 | Dimension row counts against source (Product 606, Customer 18,484 + 701, Territory as decided) | Match, or documented exclusion |
| KEY-01 | Order-number format in both facts: prefix, digits-only remainder, length, nulls | All conform, or the Order Key design is revised |
| KEY-02 | Order Key: one value per order, repeating across its lines; no two orders share a value; no nulls | 31,455 distinct orders (27,659 + 3,796) [V] |
| KEY-03 | Customer Key: consumer keys even, reseller keys odd; one-to-one with type + source key; no nulls; within Int64 | 19,185 rows; 0 collisions |
| KEY-04 | Referential integrity: every fact key exists in its dimension view | 0 orphans |
| KEY-05 | Key stability: keys identical across two deployments or refreshes | Identical |
| KEY-06 | Product Key equals source `ProductKey`; Sales Territory Key equals source key | Identical |
| DATE-01 | `vw_Dim_Date` continuity and uniqueness | 3,652 days, 2005-01-01 to 2014-12-31, no gaps or duplicates [V] |
| DATE-02 | Fiscal attributes from the date: FY, quarter, period | 2013-11-30 → FY2014 Q2 P05; 2013-07-01 → FY2014 P01; 2013-06-30 → FY2013 P12 |
| DATE-03 | Week attributes | Monday = weekday 1; week of 2013-11-30 starts 2013-11-25 |
| CFG-01 | Exactly one active cutoff row | 2013-11-30 |
| CFG-02 | `vw_Param_AsOfDate` contains no date after the active cutoff; Executive profile flags month-ends from 2012-12-31 only | 12 selectable dates |
| CFG-03 | Every rule, event and metric row has an approval or qualification status; inactive rules are ignored; no active rule suppresses | Pass |

### 3.1 SQL script map

| Script | Runs now? | Covers |
|---|---|---|
| `sql/validation/01_source_validation.sql` | **Yes** (source only, read-only) | KEY-01; source-side preconditions for KEY-02, KEY-03, KEY-04 (`PRE-*`); NA territory; date dimension; source baselines for SRC-01/02 |
| `sql/validation/10_reporting_validation.sql` | Executed 2026-12-09 (×2, and again after the §9.4 migration) | SRC-01..04, KEY-01c, KEY-02..06, DATE-01..03, CFG-01..04 (expected values from original warehouse tables) |
| `sql/validation/60_comparability_prerequisites.sql` | Executed 2026-12-09 | Coverage evidence; CMP-02 on the six primary KPIs; boundary test (§9.4) |
| `sql/validation/61_affected_flag_filter_validation.sql` | Executed 2026-12-09 | Supporting metrics; behavior under category, region and country filters (§9.4) |
| `sql/validation/70_config_state.sql`, `71_config_deployment_rehearsal.sh` | Executed 2026-12-09 | Canonical configuration dump; fresh-deployment rehearsal in tempdb and refusal tests (§9.4, §9.5) |
| `sql/validation/20_performance_baseline.sql` | Executed 2026-12-09 (×3) | PERF-01 (PERF-02 actual plans captured via `SET STATISTICS XML`) |
| `sql/validation/30_kpi_reconciliation.sql` | Executed 2026-12-09 | Independent reconciliation of the six primary KPIs at every channel × calendar-year / fiscal-year cell (satisfies the SQL-layer part of BASE-01; the model-level BASE tests were run for G2, see below) |
| `sql/validation/40_model_reconciliation.sql` | Executed 2026-12-09 | G2 independent reconciliation: all nine base measures in 8 filter contexts plus empty contexts, and non-additive distinct counts, computed from the original warehouse tables only (not the views). Compared with DAX results in §9.2 |

| `sql/validation/50_time_intelligence_reconciliation.sql` | Executed 2026-12-09 | G3 independent reconciliation: CY and PY windows computed with their own date arithmetic, and CY, PY, Var, Var % of the six primary KPIs for every Executive month-end, four non-Executive dates, six periods, both calendar types, three channel scopes and six dimension-filter contexts. Original warehouse tables only. About 3–4 minutes on this machine |
| `sql/validation/100_customer_foundation_validation.sql` | Executed 2026-12-11 | Customer Analytics SQL foundation CA-CFG, CA-ORD, CA-SEQ, CA-LEAK, CA-SNP, CA-DEC, CA-DET (§9.20). Expected values from original warehouse tables; about 10 s |
| `sql/validation/101_customer_model_oracle.sql` | Executed 2026-12-11 | Independent oracle for the Step 28.2 customer measures (§9.21): original warehouse tables only, literal windows, bands, deciles and warning boundaries. Run by `run_customer_model_checks.ps1` |
| `sql/validation/102_customer_completion_oracle.sql` | Executed 2026-12-12 | Independent oracle for the Step 28.5 page checks (§9.25): monthly Active / New / Returning for the trailing 12 months, Active by first observed year, and lifecycle cells with totals; original warehouse tables only |

`PRE-*` results validate the design inputs; they do **not** substitute for the matching reporting-layer test. KEY-05 needs two deployments or refreshes: the script records a key fingerprint to compare. CFG-02's twelve dates assume the approved cutoff and Executive profile.

## 4. Model tests

| ID | Check | Expected |
|---|---|---|
| MOD-01 | Model row counts equal the views | Match SRC results |
| MOD-02 | Relationships many-to-one, single direction, no blank-member rows | 0 blank rows on the one side |
| MOD-03 | Data types: Int64 keys, Date dates, Fixed Decimal amounts | Pass |
| MOD-04 | Auto date/time off; implicit measures discouraged; technical columns hidden; `Dim_Date` marked | Pass |
| BASE-01 | Six KPIs plus supporting metrics, all data, by channel, against independent SQL | Exact (amounts to 0.01) |
| BASE-02 | Same by month, territory and category, and representative combinations | Exact |
| BASE-03 | Distinct counts (Orders, Active Customers) never summed across months or categories | Match SQL `COUNT(DISTINCT)` |
| BASE-04 | Gross Margin % blank when Net Sales is zero; negative Gross Profit preserved | Pass |

### 4.1 DAX script map

Saved, read-only queries. Run each `EVALUATE` block separately against the open model (Desktop DAX query view, DAX Studio, or `powerbi-modeling-mcp`). Query-scoped `DEFINE MEASURE` does not change the model. Expected values are in the header of each file and in §9.2.

| Script | Covers | SQL counterpart (original warehouse tables) |
|---|---|---|
| `dax/validation/01_model_integrity.dax` | MOD-01 row counts, MOD-02 orphan keys, date continuity, KEY-05 key fingerprint (run after each refresh and compare) | `10_reporting_validation.sql` (SRC, KEY-05) for the views; the model must equal them |
| `dax/validation/02_base_measures.dax` | BASE-01/02 all data and ten filter contexts (channel, month, territory, category, combined, empty), BASE-04 negative Gross Profit and blank logic | `40_model_reconciliation.sql` section 1 (same context labels); `30_kpi_reconciliation.sql` for the six KPIs by channel and year |
| `dax/validation/03_non_additive_counts.dax` | BASE-03 sums of per-group distinct counts against totals | `40_model_reconciliation.sql` section 2 |
| `dax/validation/10_reporting_date_parameters.dax` | G3, self-checking (Expected, Actual, Result): ASOF-01, ASOF-02 and ASOF-04 model side, parameter defaults and invalid selections, weekday, leap-year, R12M, fiscal, calendar and quarter transition windows, wrapper pass-through | Literal expectations from metrics.md §4–§5 and the original tables |
| `dax/validation/11_time_intelligence_sweep.dax` | G3 sweep: TI-01, TI-02, TI-08..TI-10, CTX-01, window pass-through (8 context blocks) | `50_time_intelligence_reconciliation.sql` |
| `dax/validation/12_comparison_context.dax` | G3, self-checking: CTX-02 pass-through, multiple-item selection, Dim_Date filter replacement, non-additive metrics, empty contexts, negative values, Var % safeguards, percentage-point margin variance | Literals from `50_…` results; two-formulation consistency checks |
| `dax/validation/run_g3_reconciliation.ps1` | Runs file 11 over ADOMD (client shipped with Desktop) and the SQL script, compares every cell, checks weekday alignment, TI-10, R12M shape, ASOF override and pass-through | Usage in the script header (`-Port` of the open Desktop instance) |
| `dax/validation/13_comparison_warnings.dax` | G4, self-checking: selected and metric channel scope, warning order, pass-through, invalid selection, N/M | Literals from metrics.md §7–§8 |
| `dax/validation/run_g4_warning_checks.ps1` | G4 grid: warnings against the oracle, and mathematical safeguards, for 18 dates × 2 calendar types × 6 periods × 4 channel selections × 9 metrics | `sql/validation/80_expected_warnings.sql` |
| `dax/validation/run_dax_files.ps1` | Runs whole DAX files and records every value (regression of 01–03, 10, 12) | — |
| `dax/validation/run_g5c_format_checks.ps1` | G5C grid: displayed text of every comparison and trend item against text re-derived from the raw values | — |
| `dax/validation/17_presentation_tests.dax` | G5C, self-checking: titles, title independence and pass-through, measure formats against the catalog | Literals from metrics.md §5 and §7 |
| `dax/validation/run_customer_model_checks.ps1` | Step 28.2 customer measures: windows, flow KPIs, New + Returning = Active, explicit CY/PY, status, customer warnings, same-day orders, snapshot state, bands, deciles, shares, isolation, unsupported dates, field parameters (§9.21) | `sql/validation/101_customer_model_oracle.sql` |
| `dax/validation/run_customer_completion_checks.ps1` | Step 28.5 page checks against `102_customer_completion_oracle.sql`: trend months, cohort counts and shares, fixed Net Sales deciles under both value selections, lifecycle cells and totals, Lifecycle measures = Observed measures, tooltip notes |
| `dax/validation/run_heatmap_checks.ps1` | Step 28.4d/28.5: heatmap colour per matrix cell for each lifecycle metric and territory context: exact expected colour on the linear scale, endpoints, monotonic darkening, blank totals |
| `dax/validation/check_model_metadata.ps1` | BPA-02, static TMDL check with no Desktop or database: sort-by targets and sources, field parameter group-by columns and hierarchy levels must not have `isAvailableInMdx = false`, and every referenced column must exist. Run after every TMDL edit and before opening Desktop | — |

The self-checking files read KPI values with `CALCULATE(FORMAT([Measure], …), <filters>)` so the calculation item applies to the KPI itself; a query measure that wraps a KPI is outside `Config_MetricCatalog` and is deliberately not transformed (CTX-02h).

Differences that are expected, not defects: SQL returns no row for an empty context where DAX returns blanks, SQL shows 0 consumers or resellers where DAX returns BLANK, and SQL lists only groups with sales (38 months, 4 categories) where DAX lists all model members (120, 5).

## 5. Time intelligence and reporting date tests

| ID | Check | Expected (from evidence) |
|---|---|---|
| TI-01 | Every KPI × six periods × CY and PY × Fiscal and Calendar at 2013-11-30, against independent SQL | Exact |
| TI-02 | Same at 2012-12-31, 2013-02-28, 2013-06-30, 2013-07-31 | Exact |
| TI-03 | Internet fiscal YTD at 2013-11-30 | Net Sales 7,824,451 vs 2,527,768; Orders 9,943 vs 1,446 [V] |
| TI-04 | Reseller Gross Profit, fiscal YTD at 2013-11-30 | −17,874 [V] |
| TI-05 | Daily at 2013-11-30 | Internet Net Sales 35,496.03; PY date 2012-12-01; Reseller blank [V] |
| TI-06 | WTD at 2013-11-30 (2013-11-25 to 11-30) | Internet 324,214.73; Reseller 3,416,234.85 [V] |
| TI-07 | Leap year: MTD PY at 2013-02-28 ends 2012-02-29 and includes its 2,885,359 reseller posting | Pass [V] |
| TI-08 | R12M at month-ends is twelve whole months for CY and PY | Pass |
| TI-09 | Calendar Type changes YTD and trend year boundaries but not QTD | Pass |
| TI-10 | CY windows never include transactions after the effective date | Pass |
| ASOF-01 | No selection → effective date equals the active cutoff | 2013-11-30 |
| ASOF-02 | Earlier selection overrides; reset bookmark returns to the default | Pass |
| ASOF-03 | After an approved cutoff change and refresh, the default follows without republishing | Pass |
| ASOF-04 | Report-level profile filter limits selection to month-ends from 2012-12-31 | Pass |
| CTX-01 | `Calc_Comparison` under channel, territory, category and Customer Type filters | Matches independent SQL |
| CTX-02 | Calculation items do not alter measures outside `Config_MetricCatalog` | Pass |

## 6. Comparability, blank and format tests

Revised 2026-12-09 for the warning-only policy ([metrics.md](metrics.md) §8). The earlier suppression tests are superseded.

| ID | Check | Expected |
|---|---|---|
| CMP-01 | Displaced-posting warning over every selectable month-end, all periods, both calendar types | Appears exactly on the windows in [metrics.md](metrics.md) §8, flagged metrics only; none at 2013-11-30 |
| CMP-02 | Each metric: PY window value with and without the displaced postings | Determines which metrics can be affected (**done**, §9.4) |
| CMP-03 | Reseller Daily and WTD: warning for Reseller-only and combined selections, none for Internet only; variance shown | Pass |
| CMP-04 | Channel scope uses the channel selection (not row presence or other filters) and the metric's inherent channel scope | Pass |
| CMP-05 | Coverage warning by channel: only where a window extends outside accepted coverage | Pass |
| CMP-06 | Composition warning: Internet included, CY reaching and PY ending before 2012-12-28, sensitive metrics only | Pass |
| CMP-07 | Multiple warnings: de-duplicated, in precedence order | Pass |
| CMP-08 | No rule suppresses: CY, PY, Var, Var % unchanged from G3 in every context | Identical to independent SQL |
| NULL-01 | No qualifying transactions → blank numbers; status Not available; warnings still shown | Pass |
| FMT-01 | Var and Var % numeric blank when unavailable; display items show N/A and N/M per [metrics.md](metrics.md) §7 | Pass |
| FMT-02 | Gross Margin % variance in percentage points; Var % not applicable | Pass |
| FMT-03 | Zero variance neutral; favorable direction from metric metadata | Pass |

## 7. Trends, parameters and thin-report tests

| ID | Check | Expected |
|---|---|---|
| TRD-01 | Three trend types, completed months only, full PY context versus comparable PY | Pass |
| TRD-02 | Cumulative YTD distinct counts recalculated over the elapsed range | Match SQL |
| PARAM-01 | Defaults: YTD, Fiscal, Net Sales, Monthly CY vs PY | Pass |
| PARAM-02 | `Param_MatrixKPI` and `Param_TrendKPI` field parameters work with `Calc_Comparison` (matrix layout and trend items), independently of each other and of the KPI cards | Pass |
| RPT-01 | Thin report on a live connection: field parameters, calculation group, report-level filters, bookmarks | Pass (validation-only report, not published) |

## 8. Performance and best practice

Baselines are recorded before any optimization.

| ID | Measure | Tool |
|---|---|---|
| PERF-01 | SQL elapsed time, CPU time, logical reads per view | `SET STATISTICS TIME, IO` |
| PERF-02 | SQL execution plans per view | Actual execution plans |
| PERF-03 | Power Query folding and refresh duration | Query diagnostics, refresh timing |
| PERF-04 | Model size and column cardinality | VertiPaq statistics |
| PERF-05 | DAX query duration (matrix, KPI cards, trends) | Server timings / trace |
| PERF-06 | Report visual performance | Performance Analyzer |
| BPA-01 | Best-practice analysis of the model | Available best-practice tooling; findings fixed or justified in §9 |
| BPA-02 | Engine metadata dependencies: no sort-by, group-by or hierarchy column has `isAvailableInMdx = false`; each sorted value has exactly one sort value (checked in SQL on the source view) | `dax/validation/check_model_metadata.ps1`; SQL `GROUP BY` on the view |

Offline TMDL parsing (TOM deserialization or MCP `ConnectFolder`) proves syntax and name resolution only. It does not prove the Analysis Services engine in Desktop accepts the model: the engine also requires attribute hierarchies on sort-by, group-by and hierarchy columns, which only BPA-02 checks before Desktop opens the model. Engine compatibility is confirmed only when Desktop opens the project and a refresh succeeds.

## 9. Results log

**Index.** Entries are dated records of the state at that time. A "pending" or "offline only" note is closed by the later acceptance entry for the same scope.

| Scope | Sections |
|---|---|
| SQL reporting layer (G1) | 9.1 |
| Core model (G2) | 9.2 |
| Reporting date and time intelligence (G3) | 9.3 |
| Comparability (G4) | 9.4–9.5 |
| Trends, KPI selectors, formats, model readiness (G5) | 9.6–9.9 |
| Executive Overview | 9.10–9.11 |
| Product Performance | 9.12–9.15 |
| Channel & Territory Performance | 9.16–9.19 |
| Customer Analytics: SQL foundation and model | 9.20–9.21 |
| Customer Analytics: report page and refinements | 9.21a–9.21e, 9.22–9.24 |
| Customer Analytics: final validation | 9.25 |
| Reseller & Sales Force Analytics | 9.26–9.30 |
| Corporate branding and visual consistency | 9.31–9.33 |
| Model organization and governance | 9.34–9.38 |
| About page | 9.39 |

Sections 9.21a–9.21e were previously a second set numbered 9.17–9.21.

The first table below records the source-side preconditions for G1.

| Date | Gate | Test IDs | Environment | Result | Evidence | Notes |
|---|---|---|---|---|---|---|
| 2026-12-09 | G1 (source side) | KEY-01a, KEY-01b | localhost, SQL Server 2025, `AdventureWorksDW2025` (read-only) | Passed | [01_source_validation_2026-12-09.txt](../sql/validation/results/01_source_validation_2026-12-09.txt) | All 121,253 order numbers are `SO` + 5 digits; no NULLs |
| 2026-12-09 | G1 (preconditions; not the reporting-layer tests) | 26 `PRE-*` checks (GRAIN, KEY-02, KEY-03, ID, RI, DATE-01, DIM) and BASE-SRC-01a..b | same | Passed (30 PASS, 0 FAIL, 8 INFO in the run) | same | No grain duplicates; 31,455 orders map to 31,455 keys; 19,185 collision-free Customer Keys; no identity conflicts; no orphan keys; key 11 has no sales; DimDate 3,652 days, no gaps |
| 2026-12-09 | G1 (baseline) | BASE-SRC-02a..f, PRE-KEY-02e, PRE-DIM-03 | same | Recorded (INFO) | same | Totals below; maximum Order Key 150,247; no sold product lacks a subcategory |

**Source baselines for reconciliation (original tables, 2026-12-09):**

| Channel | Rows | Quantity | Sales Amount | Total Product Cost |
|---|---:|---:|---:|---:|
| Internet | 60,398 | 60,398 | 29,358,677.2207 | 17,277,793.5757 |
| Reseller | 60,855 | 214,378 | 80,450,596.9823 | 79,980,114.3790 |

### 9.1 G1 execution: reporting layer (2026-12-09, localhost, SQL Server 2025, `AdventureWorks_Reporting` deployed from `deploy_all.sql`)

| Date | Gate | Test IDs | Result | Evidence | Notes |
|---|---|---|---|---|---|
| 2026-12-09 | G1 | Deployment: preflight, `deploy_all.sql` run 1 | Passed | [deploy_run1](../sql/validation/results/deploy_run1_2026-12-09.txt), [inventory](../sql/validation/results/deployed_inventory_2026-12-09.txt) | Database absent beforehand; 6 tables + 7 views created; both source databases untouched |
| 2026-12-09 | G1 | SRC-01a..b, SRC-02a..b, SRC-03, SRC-04a..d | Passed (9/9) | [run 1](../sql/validation/results/10_reporting_validation_run1_2026-12-09.txt) | Row counts, sums, grain and dimension counts match the original warehouse tables |
| 2026-12-09 | G1 | KEY-01c, KEY-02a..e, KEY-03a..c, KEY-04a..f, KEY-06a..c | Passed (18/18) | same | 31,455 orders ↔ 31,455 Order Keys; 19,185 Customer Keys; 0 orphans; key 11 exclusion safe |
| 2026-12-09 | G1 | DATE-01a..b, DATE-02a..b, DATE-03a..c | Passed (7/7) | same | 2013-11-30 = FY2014 Q2 P05; week of 2013-11-30 starts 2013-11-25 |
| 2026-12-09 | G1 | CFG-01, CFG-02a..c, CFG-03a..d | Passed (8/8; SQL side) | same | CFG-03's "inactive rules are ignored" is a DAX behavior and stays Planned for G4 |
| 2026-12-09 | G1 | KPI-RECON ×6 (Net Sales, Gross Profit, Gross Margin %, Orders, Units Sold, Active Customers) | Passed (0 mismatches in 29 cells each) | [30_kpi_reconciliation](../sql/validation/results/30_kpi_reconciliation_2026-12-09.txt) | Exact; distinct counts recomputed per cell |
| 2026-12-09 | G1 | Repeat deployment (idempotency) | Passed | [deploy_run2](../sql/validation/results/deploy_run2_2026-12-09.txt), [state before](../sql/validation/results/config_state_before_run2.txt) / [after](../sql/validation/results/config_state_after_run2.txt) | Run 2 inserted nothing: all config row counts and checksums and the 56-object count identical |
| 2026-12-09 | G1 | KEY-05 key stability | Passed | [run 1](../sql/validation/results/10_reporting_validation_run1_2026-12-09.txt) vs [run 2](../sql/validation/results/10_reporting_validation_run2_2026-12-09.txt) | Fingerprint identical across the two deployments: `121253 \| 14023312827 \| 2317418435 \| 642409265`. Run 2 also 42 PASS / 0 FAIL / 1 INFO. Not a Power BI refresh test (G2) |
| 2026-12-09 | G1 | PERF-01 (3 runs), PERF-02 | Recorded | [20_performance runs](../sql/validation/results/), [plans](../sql/validation/results/) | See below. Baselines only; no optimization |

**Totals (reporting layer, run 1):** 42 PASS, 0 FAIL, 1 INFO (KEY-05 fingerprint) in `10_reporting_validation.sql`; 6/6 PASS in `30_kpi_reconciliation.sql`.

**Six-KPI reconciliation, all data (source tables vs reporting views, identical):**

| Channel | Net Sales | Gross Profit | Gross Margin % | Orders | Units Sold | Active Customers |
|---|---:|---:|---:|---:|---:|---:|
| Internet | 29,358,677.2207 | 12,080,883.6450 | 41.1492% | 27,659 | 60,398 | 18,484 |
| Reseller | 80,450,596.9823 | 470,482.6033 | 0.5848% | 3,796 | 214,378 | 635 |
| All channels | 109,809,274.2030 | 12,551,366.2483 | 11.4301% | 31,455 | 274,776 | 19,119 |

Gross Profit is standard-cost based. Currency is unconfirmed; no symbol applies.

**Development-time checks (not gate results):**
- Malformed order numbers: `SO123456`, `XX12345`, `SO12A45` and NULL each raise a conversion error that names the value; `SO43697` returns 87,394. This exercises the Order Key expression on literals; the source data contains no malformed value to test the deployed view.
- Conflict-detection predicate: tested on a temporary copy of `config.MetricCatalog` with one altered value (1 conflict detected). The seed script's `RAISERROR` path itself was not exercised against the live tables, to avoid altering reviewed configuration.
- Wrong-database guard: run in `master`; it raised the error and suppressed the following batch.

**SQL performance baseline (PERF-01), three runs, `CHECKSUM(*)` over every column, warm after run 1:**

| View | Rows | CPU ms (r1 / r2 / r3) | Elapsed ms (r1 / r2 / r3) | Logical reads (run 1) |
|---|---:|---|---|---|
| `vw_Fact_Sales` | 121,253 | 234 / 265 / 172 | 251 / 257 / 240 | 2,924 (Reseller 1,680 + Internet 1,244) |
| `vw_Dim_Customer` | 19,185 | 31 / 47 / 31 | 54 / 50 / 37 | 1,041 (DimCustomer 981, DimGeography 34, DimReseller 26) |
| `vw_Dim_Product` | 606 | 16 / 0 / 0 | 7 / 7 / 4 | 259 |
| `vw_Dim_Date` | 3,652 | 16 / 31 / 16 | 26 / 23 / 21 | 8 |
| `vw_Dim_SalesTerritory` | 10 | 0 / 0 / 0 | 0 / 0 / 0 | 6 |
| `vw_Dim_SalesChannel` | 2 | 0 / 0 / 0 | 0 / 0 / 0 | 0 |
| `vw_Param_AsOfDate` | 3,256 | 15 / 0 / 16 | 9 / 8 / 7 | 6,523 (DateSelectionProfile 6,513: per-row join of a 3-row table) |

Actual plans: `vw_Fact_Sales` scans both fact tables (clustered index scan ×2, concatenation, estimated subtree cost 2.39); `vw_Dim_Customer` cost 1.07 (4 scans, merge join, hash match). Plan files: `sql/validation/results/plan_*.sqlplan`. The `DateSelectionProfile` reads in `vw_Param_AsOfDate` are the only conspicuous number; at 7–9 ms it is not optimized (baseline first).

**G1 limitations (carried forward):**
- **Malformed Order Key error path:** tested on literal values only. The source contains no malformed order number, so the deployed view's error path has not been exercised on real data.
- **Configuration conflict testing:** the conflict predicate was tested on a temporary copy only. The seed script's `RAISERROR` path was not run against live configuration.
- **Provisional metric configuration:** `config.MetricCatalog` format strings, Standard Product Cost direction (Neutral) and undetermined sensitivity flags (NULL) are provisional ([architecture.md](architecture.md) §13), as is the cutoff's approval date (2026-12-08, the commit date of the policy).
- **Historical coverage and anomaly rules** (as of G1; configuration since updated, §9.4): coverage boundaries are NULL and inactive; the displaced-posting and coverage suppression rules are inactive pending validation (CMP-02, CMP-05) and approval. Only their metadata and activation state were checked (CFG-03a..d), not their behavior.
- **Window-specific reseller warnings:** the Reseller posting-concentration, Daily/WTD suppression and composition rules are seeded and active, but whether they evaluate correctly for a given window, channel selection and metric is untested until DAX exists (CMP-03, CMP-04, CMP-06, CMP-07, G4).
- **Not a Power BI refresh:** KEY-05 compared two SQL deployments; refresh stability is a G2 test.

**Remaining before later gates:** DAX and visual performance (G5); CFG-03 "inactive rules ignored" and all comparability tests (G4); TI/ASOF/CTX (G3); TRD/PARAM/RPT/BPA (G5). (Folding, refresh duration, VertiPaq statistics and the model BASE tests were executed for G2, §9.2.)

**G1 status: PASSED** for all required SQL-layer tests (SRC, KEY, DATE (SQL), CFG (SQL side), SQL performance baseline). No exceptions requested.

### 9.2 G2 execution: core model (2026-12-09, Power BI Desktop 2.160.1233.0, local engine, compatibility level 1606, model `AdventureWorks Sales`, source `AdventureWorks_Reporting` on localhost)

Model-side evidence: [g2_model_results_2026-12-09.txt](../sql/validation/results/g2_model_results_2026-12-09.txt). Independent SQL: [40_model_reconciliation.sql](../sql/validation/40_model_reconciliation.sql) → [results](../sql/validation/results/40_model_reconciliation_2026-12-09.txt), which reads only the original warehouse tables. Model queries: the saved DAX files in [dax/validation/](../dax/validation/) (§4.1). The G2 queries were first run ad hoc through `powerbi-modeling-mcp`; the saved files were then re-executed on the reopened `Executive Overview` project (same day) and reproduced every value in the evidence file. The reconstructed forms differ in syntax from the ad hoc ones (for example, one query-scoped measure instead of repeated `FORMAT` calls) but not in logic. The evidence file keeps the results.

| Date | Gate | Test IDs | Result | Notes |
|---|---|---|---|---|
| 2026-12-09 | G2 | MOD-01 row counts | Passed (6/6) | Fact_Sales 121,253; Dim_Date 3,652; Dim_Product 606; Dim_Customer 19,185; Dim_SalesChannel 2; Dim_SalesTerritory 10. 58 source-backed columns (2+4+25+11+7+9) |
| 2026-12-09 | G2 | MOD-02 relationships and integrity | Passed | 5 active, many-to-one, single-direction relationships; 0 fact rows without a match in any dimension; Dim_Date has 0 gaps and 0 duplicates |
| 2026-12-09 | G2 | MOD-03 data types | Passed | Int64 keys; Date dates; Sales Amount and Total Product Cost are Fixed Decimal (Currency); Order Quantity Int64 |
| 2026-12-09 | G2 | MOD-04 model settings | Passed | Auto date/time off (`__PBI_TimeIntelligenceEnabled = 0`); `discourageImplicitMeasures` on; keys, sort helpers and all Fact_Sales columns hidden; Dim_Date data category Time |
| 2026-12-09 | G2 | BASE-01 all data, 9 measures | Passed | Identical to SQL at 4 decimals (Net Sales 109,809,274.2030; Standard Product Cost 97,257,907.9547; Gross Profit 12,551,366.2483; Gross Margin % 0.1143015136; Orders 31,455; Units 274,776; Active Customers 19,119; Consumers 18,484; Resellers 635). By channel also identical |
| 2026-12-09 | G2 | BASE-02 filter contexts | Passed (8/8 with sales, 3/3 empty) | Channel ×2, calendar month, territory country, category, a four-way combination, and Reseller FY2014 P01–P05, all identical to SQL for all nine measures (Gross Margin % to 10 decimals). Empty contexts return BLANK |
| 2026-12-09 | G2 | BASE-03 non-additive counts | Passed | Active Customers summed by month 30,743 and by category 33,086 (not the 19,119 total); Orders by category 50,398 (not 31,455). Identical to SQL sums of per-group distinct counts |
| 2026-12-09 | G2 | BASE-04 blank/zero, negative GP | Passed, limited | Negative Gross Profit preserved (−17,873.9048 Reseller FY2014 P01–P05; −295,131.7013 in the combined context). Gross Margin % is blank when Net Sales is blank; `DIVIDE(0,0)` is blank. **Limitation:** no context in this data has rows with a Net Sales of exactly 0 (0 lines ≤ 0), so "blank when zero" and "genuine zero preserved" were verified at expression level and on empty contexts only |
| 2026-12-09 | G2 | KEY-05 refresh stability | Passed | Two full model refreshes: row count and sums of Order, Customer, Product, Territory and Channel Keys identical, and equal to the G1 values for the first three components. The `CHECKSUM_AGG` component of the G1 fingerprint has no DAX equivalent and was not compared |
| 2026-12-09 | G2 | Hierarchies and sorting | Passed | Five hierarchies with levels in the approved order; each sort column maps one-to-one to its label (0 mismatches). City names repeat across states (558 names, 582 paths): expected |
| 2026-12-09 | G2 | PERF-03 query folding | Passed (indirect evidence) | Each of the six queries reached SQL Server as one `SELECT` of its explicit column list from its view; no local operations. Statements read from the connection's last request after refresh, not live; "View Native Query" was not run |
| 2026-12-09 | G2 | PERF-03 refresh duration | Recorded | Full model refresh 4.3 s and 2.6 s wall clock (includes tool overhead; engine-reported duration not captured) |
| 2026-12-09 | G2 | PERF-04 VertiPaq | Recorded | Column segments and indexes sum to about 1.9 MiB (Fact_Sales 1.30 MB). **This is not total model memory:** a usable dictionary total, hierarchy and relationship structures and engine overhead were not measured (see limitations). Highest cardinality: Order Key 31,455, Customer Key 19,119 (fact) / 19,185 (dimension), Customer Name 19,099 |
| 2026-12-09 | G2 | PBIP serialization | Passed | TMDL exported by the modeling MCP; folder reloads offline (7 tables, 9 measures, 5 relationships); report shell validated by `powerbi-report-author validate` (0 errors, 0 warnings) |
| 2026-12-09 | G2 | PBIP reopen in Power BI Desktop | Passed | `Executive Overview.pbip` opened from disk in a new Desktop instance (window "Executive Overview", model `AdventureWorks Sales`, report bound by relative path). After a full refresh all measures and the key sums matched the first session exactly. The file was not re-saved by Desktop |

**Totals:** 15 checks recorded: 13 passed (BASE-04 and folding with the limitations stated), 2 baselines recorded (refresh duration, VertiPaq), 0 failed, 0 pending.

**G2 limitations and notes (carried forward):**
- **Zero versus blank:** no zero-valued Net Sales context exists in the data, so the blank-versus-zero rule for Net Sales is not demonstrated on real zeros (BASE-04, NULL-01 in G4).
- **Folding evidence is indirect:** read from SQL Server's last statement per Mashup connection. Query Diagnostics or "View Native Query" in Desktop would confirm it from the Power Query side.
- **Refresh timings** are wall clock around the tool call, from one machine, warm cache. They are baselines, not benchmarks.
- **VertiPaq is incomplete:** the 1.9 MiB is the sum of column-segment and index sizes only, not the model's memory footprint. String-column dictionary sizes read about 1 MB per column even for columns with 2–10 values (apparently a fixed floor in this statistic), so the dictionary total (24.5 MB) is treated as overstated. The `Dim_Date[Date Key]` distinct-state statistic (91,131) is inconsistent with 3,652 rows and was not relied on. No total memory, `.pbix` or `.abf` size was measured, so the model size baseline is partial.
- **Compatibility level 1606** is Desktop's default and was not forced. DAX user-defined functions (Milestone 3 evaluation) depend on the level and build.
- **Hidden `RowNumber` and placeholder columns:** the engine adds one hidden system column per table, and `*Measures` needs one hidden `Placeholder` column to exist as a table. Neither is a source-backed column.
- **Measure formats** carry no currency symbol. Formats on Orders, Units Sold and the customer measures are `#,##0`; Gross Margin % is `0.00%`. These are not the provisional `config.MetricCatalog` format strings and are reconciled in Milestone 3–5.

**G2 status: PASSED** for the required tests (MOD, BASE, folding, refresh and VertiPaq baselines). No exceptions requested. The limitations above are recorded, not waived. Gates **G3–G5 remain pending**: time intelligence, comparability, trends, parameters and formatting are untested because they do not exist yet. The key fingerprint comparison is partial (no `CHECKSUM_AGG` equivalent) and the measure format strings are interim.

### 9.3 G3 execution: reporting date and time intelligence (2026-12-09, Power BI Desktop 2.160.1233.0, compatibility level 1606, model `AdventureWorks Sales`)

Implementation: [architecture.md](architecture.md) §7.5. Evidence in `sql/validation/results/`: [g3_reconciliation](../sql/validation/results/g3_reconciliation_2026-12-09.txt) (cell-by-cell DAX vs SQL), [50_time_intelligence_reconciliation](../sql/validation/results/50_time_intelligence_reconciliation_2026-12-09.txt) (raw independent SQL output, 31,008 values), [g3_dax_tests](../sql/validation/results/g3_dax_tests_2026-12-09.txt) (files 01–03, 10, 12), and the same two runs repeated on the reopened project ([reconciliation](../sql/validation/results/g3_reconciliation_reopened_2026-12-09.txt), [DAX tests](../sql/validation/results/g3_dax_tests_reopened_2026-12-09.txt)). The independent SQL reads only the original `AdventureWorksDW2025` tables and computes every window boundary itself; the approved cutoff and the Executive Overview earliest date are its only shared inputs.

**Sweep scope (automated):** 8 contexts × As Of Dates × 2 calendar types × 6 periods × 3 channel scopes (Internet, Reseller, all) × 4 items (CY, PY, Var, Var %) × 6 primary KPIs, plus the 4 window boundaries. Contexts: ALL (all 12 Executive month-ends, 2012-12-31 to 2013-11-30); OVR (2012-02-29, 2013-01-20, 2013-03-03, 2013-11-15: daily selection outside the Executive profile); and, at 2013-02-28, 2013-06-30 and 2013-11-30, Sales Territory Country = United States, Category = Bikes, Customer Type = Reseller, Category in {Accessories, Clothing}, Europe + Bikes + Consumer, and a Dim_Date filter (Calendar Year = 2010).

| Date | Gate | Test IDs | Result | Notes |
|---|---|---|---|---|
| 2026-12-09 | G3 | TI-01, TI-02 | Passed | 31,008 cells (25,106 non-blank), **0 mismatches**: amounts and counts exact at 4 decimals, Gross Margin % and Var % within 1e-9, blanks identical. All 12 selectable month-ends, not only the listed dates |
| 2026-12-09 | G3 | TI-03 | Passed | Internet fiscal YTD at 2013-11-30: Net Sales 7,824,450.53 vs 2,527,768.0614; Orders 9,943 vs 1,446 |
| 2026-12-09 | G3 | TI-04 | Passed | Reseller fiscal YTD Gross Profit −17,873.9048 (CY); Var −459,598.3041; Var % −104.05 % (PY positive) |
| 2026-12-09 | G3 | TI-05 | Passed | Daily 2013-11-30: Internet 35,496.03; PY date 2012-12-01 (Saturday); Reseller CY, PY, Var, Var % blank |
| 2026-12-09 | G3 | TI-06 | Passed | WTD 2013-11-25..30: Internet 324,214.73, Reseller 3,416,234.854; PY 2012-11-26..12-01. Across the 408 sweep windows, every Daily and WTD PY keeps the CY weekdays and every WTD starts on Monday (2012-12-31 one-day week; 2013-03-03 week starting in February) |
| 2026-12-09 | G3 | TI-07 | Passed | MTD 2013-02-28: PY 2012-02-01..02-29; Reseller PY 2,885,359.1992 (the 2012-02-29 posting), CY 4,047,574.0379. 2012-02-29 as As Of: MTD PY ends 2011-02-28; Daily PY 2011-03-02 (same weekday) |
| 2026-12-09 | G3 | TI-08 | Passed | R12M at every month-end: CY and PY are 12 whole months (2013-02-28: 2012-03-01..2013-02-28 vs 2011-03-01..2012-02-29). Non-month-end As Of: no R12M window (deferred rule), blank values |
| 2026-12-09 | G3 | TI-09 | Passed | Calendar Type changes YTD only; QTD identical in both. Transitions: fiscal YTD 2013-06-30 vs 2013-07-31; calendar YTD 2012-12-31 vs 2013-01-31; QTD starts at 2013-03-31, 04-30, 06-30, 07-31 |
| 2026-12-09 | G3 | TI-10 | Passed | CY Window End = As Of Date in all 408 windows |
| 2026-12-09 | G3 | ASOF-01 | Passed | No selection → 2013-11-30 = Approved Reporting Cutoff; defaults YTD and Fiscal; default CY Net Sales 22,199,965.8036 |
| 2026-12-09 | G3 | ASOF-02 | Passed (model side) | Selections 2013-02-28, 2012-12-31, 2013-11-15 override; clearing the selection (the reset bookmark's effect) returns 2013-11-30, with or without the profile filter. Every sweep row's Effective As Of Date equals its As Of Date. **The bookmark itself is built and tested with the report (RPT-01)** |
| 2026-12-10 | G3 | ASOF-03 | Passed | Completed after the G3 run: temporary cutoff change, refresh and restore (§9.9) |
| 2026-12-09 | G3 | ASOF-04 | Passed (model side) | Executive profile flag selects exactly 12 month-ends, 2012-12-31 to 2013-11-30, 0 non-month-ends; profile filter alone → cutoff; profile + 2013-06-30 → 2013-06-30; profile + non-profile date → blank. **The locked report-level filter is report work (RPT-01)** |
| 2026-12-09 | G3 | Selection boundaries and invalid selections | Passed | No date after the cutoff exists; filters to 2013-12-31 or 2004-12-31 → blank; two dates → blank effective date and blank CY; two periods or two calendar types → blank windows; two Calc_Comparison items or a non-matching item → approved metrics blank, helpers pass through |
| 2026-12-09 | G3 | CTX-01 | Passed | All six dimension-filter contexts reconcile (0 mismatches); Internet CY YTD under the channel filter 7,824,450.53 |
| 2026-12-09 | G3 | CTX-02 | Passed | Effective As Of Date, window measures, a text measure, an unrelated count and a wrapper measure are unchanged under every item; with no item the base value (109,809,274.2030) is returned; the supporting catalog metric Active Consumers is transformed (8,961 = Active Customers CY for Consumers) |
| 2026-12-09 | G3 | Calculation group filter context | Passed | A Dim_Date filter (Calendar Year 2010; Month End Date 2013-11-30) is replaced by the window: values equal the unfiltered context in all 2,736 DATEFILTER cells |
| 2026-12-09 | G3 | Non-additive metrics | Passed | CY Active Customers 9,422 and Orders 10,743 equal DISTINCTCOUNT over the whole window (and SQL `COUNT(DISTINCT)` in every cell); the sum of the five monthly Active Customers exceeds 9,422; Gross Margin % CY = CY Gross Profit ÷ CY Net Sales |
| 2026-12-09 | G3 | Empty contexts, negative values, Var % safeguards | Passed | Consumer + Reseller channel and Reseller Daily: all four items blank. 17 PY Gross Profit values in the sweep are negative (for example Reseller QTD at 2012-12-31, PY −462,236.549): Var shown, Var % blank in every one |
| 2026-12-09 | G3 | Percentage-point margin variance | Passed | Gross Margin % Var = CY − PY of the ratios (Internet Daily −0.0028423294; default 0.0310931398); Var % blank in every cell |
| 2026-12-09 | G3 | G2 regression (01–03) | Passed | Row counts, 0 orphans, date continuity, key fingerprint, all nine base measures in 11 contexts, BASE-03 sums and BASE-04 values identical to §9.2 |
| 2026-12-09 | G3 | PBIP serialization and reopen | Passed | TMDL exported by the modeling MCP (6 new table files; existing table definitions unchanged). The folder reloads offline (13 tables, 17 measures, 5 relationships). `Executive Overview.pbip` opened from disk in a new Desktop instance and fully refreshed: 4 calculation items, 0 measure or item errors, and the full sweep (0 mismatches) and all 64 DAX tests reproduced identically |
| 2026-12-09 | G3 | PERF-05 (baseline) | Recorded | Cold cache: matrix (6 periods × 4 items, one KPI) 337 ms; KPI cards (6 KPIs × 4 items) 1,868 ms, 96 % formula engine, peak about 218 MB. Sweep blocks 11–20 s each (432–1,728 rows). Independent SQL about 3–4 minutes |

**Totals:** 16 required G3 test IDs (TI-01..10, ASOF-01..04, CTX-01..02): **16 passed** (ASOF-02 and ASOF-04 model side only; ASOF-03 on 2026-12-10), **0 failed**. Supplementary checks: 64/64 self-checking DAX tests passed (44 in file 10, 20 in file 12). G2 regression passed.

**Run history (complete):** the first run of file 10 had 4 failures (ASOF-B4, PARAM-D5, TI-07b, TI-07c). They were test-design errors: those tests read the KPI through a query-scoped wrapper measure, which correctly passes through untransformed. The tests were rewritten to reference the KPI directly, and the wrapper behavior became test CTX-02h. No model change was needed. The first SQL script version was correct but slow (392 s); it was restructured (window days, context membership, one hash-join hint) and produced identical output.

**G3 limitations and notes (carried forward):**
- **Comparability not applied (G4):** every Var and Var % is unguarded. Reseller Daily and WTD variances and variances across the displaced-posting, coverage or composition boundaries are validation-only results, not approved business comparisons ([architecture.md](architecture.md) §7.5, §14).
- **Zero PY:** no context in the data has a PY of exactly zero, so the zero branch of the `PY > 0` guard is verified only by review and the negative-PY cases.
- **Partial-month R12M** is deferred: non-month-end As Of Dates have no R12M window (blank).
- **Interim formats:** Gross Margin % Var displays with `%` (value is percentage points); catalog-driven formats and N/A, N/M display items come in Milestones 4–5.
- **Matrix totals:** a period total shows the default YTD window and an item total shows the all-history base value; report visuals must disable those totals.
- **Report-side checks** (reset bookmark, locked profile filter) are carried to RPT-01;
- **`database.tmdl`:** the MCP export also wrote the Desktop session database ID, `compatibilityMode: powerBI` (Desktop default) and `language: 1033` (the model culture, en-US). None is a required setting, so the file was restored to its committed version before commit (approved); compatibility level 1606 unchanged.
- **Performance** is a baseline, not optimized. The KPI-card shape (1.9 s cold) is the main candidate for PERF-05.

**G3 status: MODEL SIDE COMPLETE** (conditionally approved 2026-12-09; ASOF-03 passed 2026-12-10). The report-side parts of ASOF-02 (reset bookmark) and ASOF-04 (locked profile filter) remain open under RPT-01. No exceptions requested. G4 (comparability) may start once its own prerequisites (coverage boundaries, displaced-posting KPI validation) are approved.

### 9.4 Comparability prerequisites and configuration (Milestone 4, 2026-12-09)

Environment: localhost; original warehouse tables read-only; configuration changes in `AdventureWorks_Reporting` only. This is **not** gate G4: no comparability DAX exists.

#### Coverage evidence

| Channel | Recorded transactions | Accepted coverage (approved) | Verified completeness |
|---|---|---|---|
| Internet | 2010-12-29 to 2014-01-28 (1,124 order dates) | 2011-01-01 to 2013-12-31 | None possible |
| Reseller | 2010-12-29 to 2013-11-29 (40 order dates) | 2011-01-01 to 2013-11-30 | None possible |

December 2010 holds three days of Internet orders and one Reseller posting. January 2014 Internet Net Sales are 45,695 against 1,874,360 in December 2013. Reseller February, April and June 2011 are empty inside accepted coverage (displaced postings).

#### CMP-02: affected metrics

Method: PY value as recorded versus with the four postings counted in their suspected months. Affected = any difference beyond rounding (amounts 0.00005, ratios 1e-9, counts exact). 34 windows are crossed by a posting: 11 matrix windows and 23 PY trend points (7 monthly, 4 cumulative calendar, 12 cumulative fiscal). No other window changed.

| Metric | Crossed windows changed, unfiltered | Flag |
|---|---:|:-:|
| Net Sales, Gross Profit, Gross Margin %, Orders, Units Sold | 34 of 34 | 1 |
| Standard Product Cost | 34 of 34 | 1 |
| Active Customers | 32 of 34 | 1 |
| Active Resellers | 32 of 34 | 1 |
| Active Consumers | 0 of 34 (also 0 in every filtered context) | 0 |

Results are the same for the Reseller and combined channel selections in these counts. Recorded minus adjusted PY in the 11 matrix windows:

| Metric | Reseller | Combined |
|---|---|---|
| Net Sales | +2.9% to +9.8% | +2.3% to +7.6% |
| Gross Profit | +22,687 to +88,073 | +0.8% to +2.9% |
| Gross Margin % (points) | +0.05 to +0.42 | −0.44 to −0.14 |
| Orders | +3.9% to +9.9% | +1.1% to +2.5% |
| Units Sold | +1.4% to +5.5% | +1.3% to +5.2% |
| Active Customers (10 windows) | +0.2% to +0.5% | +0.03% to +0.07% |

**Additional finding:** every cumulative fiscal YTD trend point from July 2011 to June 2012 is affected, beyond the February–August 2011 points recorded at discovery.

#### Filter contexts

Active Customers is unchanged unfiltered in two windows (R12M PY ending 2012-02-29; cumulative calendar YTD PY ending 2011-07-31). It stays unchanged under every region and country filter, but **changes under category filters** (3 of 4 categories and 4 of 4 respectively).

Across all 34 windows and 1,160 filtered contexts with data (channel selection × one category, region or country), flagged metrics were often unchanged: Net Sales 344, Active Customers 664. A static per-window or per-metric exception is therefore not valid across filters. (A query-time test was proposed here; it was superseded by the warning-only policy, §9.5.)

#### Configuration migration

`sql/config/30_migrate_comparability_config.sql`. The reporting cutoff, source events and source databases were not changed.

| Check | Result |
|---|---|
| Upgrade of the live deployment | Passed: 2 coverage rows added, 2 rules updated, 1 rule added, 9 flags set |
| Repeat run (seed and migration) | Passed: 0 changes; state identical |
| Fresh deployment rehearsal (temp tables in tempdb), migration run twice | Passed: second run 0 changes |
| Fresh versus upgraded configuration (all tables, excluding identity values and timestamps) | Identical |
| Unexpected state (one rule's notes altered) | Passed: migration refused; no coverage, rule or flag change |
| `10_reporting_validation.sql` after migration, with CFG-03b/c updated and CFG-04a/b added | All checks passed (44 PASS, 0 FAIL) |

**Limitations:** the suspected attributable months cannot be proven. The fresh deployment was rehearsed with temp tables, not by creating a new database. The Power BI model was not changed: it does not yet import the sensitivity flags, coverage boundaries, events or rules. Rule behavior is untested until DAX exists.

Evidence in `sql/validation/results/`: `60_comparability_prerequisites_2026-12-09.txt`, `61_affected_flag_filter_validation_2026-12-09.txt`, `config_state_before_30_migration.txt`, `config_state_after_30_run1.txt`, `config_state_after_30_run2.txt`, `30_migration_run1_2026-12-09.txt`, `30_migration_run2_2026-12-09.txt`, `71_fresh_deployment_rehearsal_2026-12-09.txt`, `71_refusal_test_2026-12-09.txt`, `10_reporting_validation_after_30_migration_2026-12-09.txt`.

### 9.5 Gate G4: comparability warnings (2026-12-09)

**Policy change:** the stakeholder replaced variance suppression with variance transparency ([metrics.md](metrics.md) §8). Earlier source investigations (§9.4, discovery §11) remain the evidence for when a warning is relevant.

**Correction before commit (conditional approval):** warnings followed only the channel selection, so with no channel filter reseller warnings appeared on Active Consumers. A warning now also requires its channel to be in the metric's inherent scope (`config.MetricCatalog.MetricChannelScope`: Active Consumers = Internet, Active Resellers = Reseller, others = All).

Environment: localhost; `Executive Overview.pbip`, saved, closed, reopened in Power BI Desktop and fully refreshed before the final model tests; compatibility level 1606; original warehouse tables read-only.

**Changes:** `sql/config/40_apply_warning_only_policy.sql` and `50_add_metric_channel_scope.sql`; model tables `Config_ComparisonRule`, `Config_SourceDataEvent`, `Config_CoverageBoundary`; four columns added to `Config_MetricCatalog`; calculation items `Var Display`, `Var % Display`, `Variance Direction`, `Comparison Status`, `Comparison Message`. The CY, PY, Var and Var % expressions were not changed (descriptions only). The reporting cutoff is unchanged (2013-11-30).

| Test | Result | Evidence (`sql/validation/results/`) |
|---|---|---|
| Warning-policy upgrade, repeat run | Passed: 4 rules changed to Warn, 4 history rows; second run 0 changes | `40_policy_run1…`, `run2…`, `config_state_before_40_policy.txt`, `config_state_after_40_run1.txt`, `…run2.txt` |
| Channel-scope upgrade, repeat run | Passed: column added, 2 metrics scoped; second run 0 changes | `50_scope_run1…`, `run2…`, `config_state_before_50_scope.txt`, `config_state_after_50_run1.txt`, `…run2.txt` |
| Fresh deployment rehearsal vs upgraded configuration | Identical | `71_fresh_deployment_rehearsal_with_50…` |
| Unexpected rule or scope state | Refused, nothing changed | `71_refusal_test_40…`, `71_refusal_test_50…` |
| Reporting validation including CFG-05 (no active suppression) and CFG-06 (metric channel scope) | 47 PASS, 0 FAIL | `10_reporting_validation_after_50_scope…` |
| CMP-01, CMP-03, CMP-05, CMP-06, inactive rules ignored (CFG-03): warnings against the independent oracle | 7,704 of 7,704 cells match; all six active warnings exercised | `g4_warning_checks_reopened…` |
| NULL-01, FMT-01..03: safeguards on the same grid | 7,704 of 7,704 (Comparable 5,944; Not available 1,754; Not meaningful 6) | same |
| CMP-04 (including metric channel scope, CHN-01a..d), CMP-07, pass-through, invalid selection, N/M | 15 of 15 | `g4_dax_warning_tests_reopened…` |
| CMP-08 and G3 regression: DAX vs independent SQL | 31,008 of 31,008 cells match; window checks 0 failures | `g4_regression_reconciliation_reopened…` |
| G2 and G3 DAX files (01–03, 10, 12) | 64 of 64 self-checks; output identical line for line to the G3 evidence | `g4_regression_dax_reopened…` |
| PBIP save, close, reopen, full refresh | Passed: refresh succeeded and the results above reproduce on the reopened model. Desktop's save changed no model content | — |

Files without `_reopened` or `_50` in their names record the earlier run, before the channel-scope correction.

Run notes: after the new source column was added, Desktop's open session kept the old table schema and refresh failed until Desktop was restarted. The first relaunch stalled while loading (no model after an hour) and was ended; the second loaded normally. One reconciliation query (`CAT_MULTI`) took 191 s in the final run; two immediate reruns took 16 s, matching earlier runs.

The sweep file `11_time_intelligence_sweep.dax` now restricts `Calc_Comparison` to its four numeric items; the new items return text and have their own tests. The first run of file 13 had 5 failures because the expected text used `TRUE` where DAX formats `True`; only the expectations were changed.

**Performance baseline** (PERF-05; cold cache, median of 5; recorded, not optimized; measured before the channel-scope correction; `g4_benchmark…`):

| Query (default selections) | 4 numeric items | Comparison Message only | Both |
|---|---:|---:|---:|
| Matrix: 6 periods, 1 KPI | 412 ms | 159 ms | 565 ms |
| Cards: 6 KPIs | 2,269 ms | 787 ms | 3,138 ms |

All nine items for six KPIs take 7,774 ms, because the display, direction and status items each re-evaluate CY and PY. The numeric shapes measured 337 ms and 1,868 ms at G3 (single cold runs); the expressions are unchanged and the cause of the difference was not investigated.

**Accepted limitations:**
- Warnings are relevance indicators, not proof of distortion. The displaced-posting warning ignores product, territory and customer filters, so it can appear where the filtered value would be unchanged (§9.4).
- Channel relevance comes from the Sales Channel selection and the metric's inherent scope. A Customer Type filter does not count as a channel selection, so a general metric filtered to Consumers still shows reseller warnings.
- Composition sensitivity is undetermined (blank) for Active Consumers, Active Resellers and Standard Product Cost, so they receive no composition warning.
- The coverage warning cannot occur at any Executive Overview date under the current cutoff; it was tested with earlier dates. The coverage end side cannot be reached at all while the cutoff caps every window.
- The partial-month rule is inactive; only its being ignored is tested.
- No context has a PY of exactly zero, so that branch is verified by review only.
- Trend-point warnings are not built (Milestone 5).

**Carried forward:**
- **Report development (Milestone 6):** presenting `Comparison Message` on the report. Until then the model supplies warnings that no visual shows.
- **G5:** performance optimization, starting with the repeated CY and PY evaluation in the display, direction and status items.

**G4 status: PASSED** (2026-12-09). All required model-side acceptance tests pass on the reopened and refreshed project; The channel-warning correction required by the conditional approval is complete. No exceptions requested.

### 9.6 Milestone 5, batch G5A: historical trends (2026-12-09)

Environment: localhost; Power BI Desktop with `Executive Overview.pbip` open; compatibility level 1606; original warehouse tables read-only (session temp tables only). No configuration or source change. Implementation: [architecture.md](architecture.md) §7.6.

**Scripts** (`dax/validation/` unless noted): `14_trend_sweep.dax` with `run_g5a_trend_reconciliation.ps1` and `sql/validation/90_trend_reconciliation.sql`; `run_g5a_trend_warning_checks.ps1` with `sql/validation/91_expected_trend_warnings.sql`; `15_trend_tests.dax` (run with `run_dax_files.ps1 -Files 15_trend_tests.dax`); `run_g5a_benchmark.ps1`.

| Test | Result | Evidence (`sql/validation/results/g5a_…`) |
|---|---|---|
| TRD-01, TRD-02: three trend types × both calendar types × 12 months × 3 channel scopes × 5 numeric items × 6 KPIs, against independent SQL | Passed: 194,400 cells, 0 mismatches (110,826 non-blank) | `trend_reconciliation` |
| As Of coverage in the same sweep | All 12 Executive month-ends with the profile filter applied; historical and leap-year boundaries (2011-01-31, 06-30, 07-31, 12-31, 2012-02-29); partial months (2012-02-15, 2013-01-20, 2013-11-15); five business-dimension filter contexts at 2013-02-28 and 2013-11-30 | same |
| Trend warnings against the independent oracle (17 As Of Dates, 3 channel selections, 6 KPIs) | Passed: 20,076 of 20,076 returned cells; no expected warning missing; 4,884 prior-year-only points carry a warning | `trend_warning_checks` |
| Warnings never suppress: Trend Var = CY − comparable PY whenever both exist; no CY or Var after the As Of Date | Passed: 20,076 of 20,076 (8,922 points show a variance and a warning) | same |
| Behavior: defaults, invalid selections, totals, axis range, Reporting Period ignored, pass-through, non-additive recalculation, agreement with matrix MTD and YTD, the displaced-posting trend points of [metrics.md](metrics.md) §8 | Passed: 19 of 19 | `trend_dax_tests` |
| Regression: G3 reconciliation | Passed: 31,008 of 31,008; window checks 0 failures | `regression_g3_reconciliation` |
| Regression: G4 warnings and safeguards | Passed: 7,704 of 7,704 each | `regression_g4_warnings` |
| Regression: DAX files 01–03, 10, 12, 13 | Passed: 64 of 64 (output identical to the G4 evidence) and 15 of 15 | `regression_dax` |
| TMDL export loads offline; live model has no measure or item errors | Passed: 18 tables, 21 measures, 15 calculation items, 5 relationships | — |

**Preliminary performance** (PERF-05; cold cache, median of 5; one 12-month trend visual; recorded, not optimized; `benchmark`):

| Query | Monthly CY vs PY | Trailing 12 Months | Cumulative YTD |
|---|---:|---:|---:|
| Net Sales: Trend CY and PY | 222 ms | 336 ms | 284 ms |
| Active Customers: Trend CY and PY | 316 ms | 482 ms | 383 ms |
| Net Sales: with tooltip items (5 items) | 675 ms | 818 ms | 924 ms |
| Net Sales: Trend Comparison Message | 367 ms | 363 ms | 504 ms |

Existing shapes re-measured after the PY window change: matrix 455 ms and six KPI cards 2,268 ms (G4: 412 and 2,269 ms).

**Run note:** the first run of the new SQL truncated the all-channel label and was corrected before any comparison; no model change resulted.

**Limitations:**
- Not yet tested: trend items in a report visual (RPT-01).
- On a partial month, the warning follows the comparable windows, not the longer full prior-year context. Executive Overview has no partial months.
- Prior-year-only points cannot receive the composition warning, which requires a comparison.
- Trend display text (N/A, N/M), direction and status items are not built.

**Reopen and refresh (completed 2026-12-09):** the saved project was opened from disk in a new Desktop instance and fully refreshed (18 tables, 21 measures, 15 calculation items, 5 relationships, 0 errors). All scripts above except the benchmark passed again with the same counts (`g5a_reopened`).

**G5A status:** conditionally approved 2026-12-09, including the same-elapsed-days rule for Trailing 12 Months in partial months ([metrics.md](metrics.md) §6); the outstanding reopen-and-refresh check has since passed.

### 9.7 Milestone 5, batch G5B: KPI selectors (2026-12-09)

Added `Param_MatrixKPI` and `Param_TrendKPI` (native field parameters; [architecture.md](architecture.md) §7.7). No measure, calculation item, relationship, database or compatibility-level change. All results below are from the project reopened from disk and fully refreshed (20 tables, 21 measures, 15 calculation items, 5 relationships, compatibility level 1606, 0 errors).

**Scripts** (`dax/validation/`): `16_kpi_selector_tests.dax` (run with `run_dax_files.ps1 -Files 16_kpi_selector_tests.dax`); `run_g5b_selector_checks.ps1`, which resolves each option's measure reference from the model, runs the visual-shaped query with that selection and compares it with SQL scripts 50, 80, 90 and 91 (default As Of Date, all channels).

| Test | Result | Evidence (`sql/validation/results/g5b_…`) |
|---|---|---|
| PARAM-01, PARAM-02: both selectors list the six primary KPIs, Net Sales first, each referencing the existing measure | Passed | `selector_dax_tests` (8 of 8) |
| Independence: 36 matrix × trend combinations leave the other selector's options and the six KPI cards unchanged; no relationships | Passed | same |
| Matrix selector, all six options: CY, PY, Var, Var % (2 calendars × 6 periods) against independent SQL; warnings against the oracle | Passed: 48 of 48 values and 12 of 12 warnings per option | `selector_checks` |
| Trend selector, all six options: five trend items (2 calendars × 3 types × 12 months) and warnings | Passed: 360 of 360 values and 72 of 72 warnings per option | same |
| Format strings returned with comparison and trend results | Passed: 52 of 52 (amounts `#,##0.00`, counts `#,##0`, margin `0.00%`, Var % `0.0%`) | same |
| Regression: trend reconciliation 194,400 cells; trend warnings 20,076; G3 31,008; G4 warnings and safeguards 7,704 each; DAX files 01–03, 10, 12 (64), 13 (15), 15 (19) | All passed, 0 mismatches | `regression` |

**Limitations:**
- Model-side only. A report visual switching fields from a slicer, the saved Net Sales default, single-select behavior and live-connection use are untested until thin-report testing (RPT-01).
- Field parameters have no model-side default; the report slicer must supply it ([architecture.md](architecture.md) §7.7).
- Performance was not re-measured; the selectors add no calculation to a visual query.
- Gross Margin % variance still formats with `%` rather than `pp` (final formatting, deferred).

**G5 status after G5B:** open.

### 9.8 Milestone 5, batch G5C: dynamic formatting and presentation (2026-12-09)

Added dynamic format strings, four trend presentation items, four title measures and the catalog format column ([architecture.md](architecture.md) §7.8); changed base measure formats and the two matrix display items. Model: 20 tables, 25 measures, 19 calculation items, 5 relationships, compatibility level 1606. No database change.

| Test | Result | Evidence (`sql/validation/results/g5c_…`) |
|---|---|---|
| FMT-01..FMT-03: displayed text for six KPIs, 8 matrix items × 6 periods and 9 trend items × 3 trend types × months, in 5 scenarios (default, calendar year, reseller N/M, early history N/A, France zero variance) | Passed: 12,264 checks, 0 failures. Rows covered: 596 positive, 122 negative, 8 zero variances, 121 percentage-point, 378 N/A, 6 N/M, 156 future trend points | `format_checks` |
| Titles: 6 matrix and 36 trend selections, invalid selections, independence, unchanged under every calculation item; measure formats equal the catalog (9 of 9) | Passed: 17 of 17 | `presentation_tests` |
| Numeric invariance: matrix reconciliation, trend reconciliation and DAX files 01–03, 10, 12 compared line by line with the G5B run | 0 differing lines (timing excluded) | `numeric_invariance` |
| Regression: matrix and trend reconciliation to SQL (the trend run reuses the SQL 90 result from G5A); matrix and trend warnings and safeguards; DAX files 01–03, 10, 12 (64), 13 (15), 15 (19), 16 (8); selector checks with the new format strings (52 of 52) | All passed, 0 mismatches | `regression_…` |
| Saved TMDL loads offline (20 tables, 25 measures, 5 relationships, level 1606) | Passed | — |

During test development the expected text was corrected three times (no thousands separator in percentages; no sign on values that round to zero; Daily compares with the same weekday 364 days earlier) and one metadata comparison was fixed. No model change resulted.

**Limitations:**
- Reopen-and-refresh of the saved project is deferred to G5E; the results above come from the live model that was then serialized.
- No report visual was tested. The percentage-point format is literal text per value, so a chart axis or data label built on margin variance needs checking in the report.
- Percentages of 1,000 % or more show without a thousands separator.
- Performance was not re-measured.

**G5 status after G5C:** open; closed on the model side in §9.9.

### 9.9 Milestone 5: final model readiness review (2026-12-10)

Environment: localhost; Power BI Desktop 2.160.1233.0, one instance at a time; compatibility level 1606. G5A, G5B and G5C approved before this review. The full G3–G5 sweeps were not repeated.

**BPA-01 (manual).** No best-practice tool is installed, so model metadata was reviewed against the authoring guidelines and [architecture.md](architecture.md) §4, §7 and §11. No findings in naming, data types, relationships (5, many-to-one, single direction), summarization, visibility, measure descriptions and folders, or DAX anti-patterns. Fixed:

| Finding | Correction |
|---|---|
| `Dim_Date[Date]` not flagged as key, although the table is categorized as Time | `isKey` set |
| `isAvailableInMdx = false` (architecture §7.3) applied to one column only | Applied to hidden columns not used for sorting (61 in total) |
| Visible table `Calc_Comparison` had no table description | Added |

Kept deliberately: columns not yet used by any measure or report (reserved for later reports).

| Test | Result | Evidence (`sql/validation/results/g5_readiness_…`) |
|---|---|---|
| ASOF-03: temporary cutoff 2013-10-31, refresh, restore 2013-11-30, refresh | Passed: default, selectable dates and CY/PY followed both changes and match independent SQL; history kept as a superseded row | `asof03` |
| RPT-01 (minimal): temporary thin report, `byPath` to a copy of the model: two field-parameter slicers, matrix and trend line using `Calc_Comparison`, title measures, report-level profile filter | Passed: each selector drove only its own visual at two different selection pairs; matrix and trend items, titles and `pp` format rendered; YTD Net Sales equals the validated value. Report deleted afterwards | Screenshot review (not retained) |
| PBIP reopen and full refresh | Passed: 20 tables, 25 measures, 19 calculation items, 5 relationships, 121,253 fact rows, 0 measure errors, cutoff 2013-11-30 | — |
| Targeted self-checks on the reopened model (files 10, 12, 15, 16, 17; 01 integrity) | Passed: 108 of 108 | `dax_reopened` |

**Not covered, carried to report development (Milestone 6):** a thin report on a live or service connection (needs a second instance or publishing); the reset bookmark; locking and hiding the profile filter; selecting in a slicer by hand (selections were set in the report definition); PERF-05 optimization and PERF-06, deferred until report visuals show a problem.

**Report-design note:** with Gross Margin % selected, the matrix omits the `Var %` column because every value is blank by design. `Var % Display` shows N/A instead if a fixed column set is wanted.

**G5 status: MODEL SIDE COMPLETE**, approved for commit 2026-12-10. The report-side acceptance tests and deferred performance work above remain open.

### 9.10 Milestone 6: Executive Overview acceptance and refinements (2026-12-10)

**Manual acceptance (user, Power BI Desktop).** Complete except tooltip refinements, which are addressed below.

| Test | Result |
|---|---|
| ASOF-02: Reset Filters | Passed, after the bookmark correction below |
| ASOF-04: locked date-profile filter | Passed |
| All six reporting periods | Passed |
| Calendar type and reporting date selection | Passed |
| Independent matrix and trend KPI selectors | Passed |
| All three historical trend types | Passed |
| Driver cross-filtering | Passed |
| Matrix and trend interaction isolation | Passed |
| Contextual warning eligibility | Passed |
| Report performance | Passed (user reports it as responsive) |

**ASOF-02 defect and correction.** The first bookmark applied data state to all visuals but captured only slicer selections, so applying it cleared visual filters, sorts and the report-level filter. The bookmark now applies to selected visuals only (the nine slicers and three driver visuals) and stores their selection, single-select setting and sort.

**PERF-06 baseline (Performance Analyzer, user, before the refinements below).** No optimization was undertaken.

| Visual | Total | DAX query |
|---|---:|---:|
| Performance matrix | 4239 ms | 2047 ms |
| Historical trend | 3097 ms | 727 ms |

PERF-06 was not re-measured after the refinements.

**Post-acceptance refinements: targeted smoke tests** (screenshot review; Fiscal YTD, Calendar R12M, Calendar YTD filtered to Reseller). Reconciliation and regression suites were not rerun.

| Refinement | Result |
|---|---|
| Trend Y-axis allows negative values | Passed: negative monthly Gross Profit is plotted. The axis is automatic, so it no longer always starts at zero |
| Driver data labels show full values (no `0.0M`) | Passed |
| KPI comparison sections without scrollbars | Passed in all three states |
| Trend series named Current Year and Prior Year (new display calculation items) | Passed |
| Header reads "Calendar year" instead of "Calendar calendar" | Passed |
| Thousands separators in percentages (format strings only) | Format applied; no value of 1,000 % or more was on screen |
| Territory rows hidden when CY and PY are both blank; CY-only rows kept | Passed: CY-only rows kept; by DAX query, Reseller Daily (all 10 territories blank) returns no rows and Reseller YTD (all active) returns 10 |
| Compact tooltips with reporting period and each warning listed once | Passed: tooltip pages rendered directly; text checked by DAX query |
| KPI- and matrix-specific tooltips; both years in driver tooltips | Configured; **hover behaviour not tested** (needs manual check) |

**Limitation: historical trend tooltip.** It stays the lightweight default (values and prior-year basis), without variance or monthly warnings. A report-page tooltip that computed them was prototyped as a DAX query and took 1.2 s per hover (1.8 s with warnings), so it was not adopted.

### 9.11 Milestone 6: final acceptance (2026-12-10)

**Status: APPROVED.** The user reported that all eight final acceptance tests passed and approved Executive Overview development. This includes the tooltip checks left open in §9.10.

**Accepted limitations:**

| Limitation | Detail |
|---|---|
| Driver tooltips repeat the hovered year | The hovered series appears once by default and again in the added CY/PY fields |
| Historical trend tooltip is lightweight | No variance or monthly warnings (§9.10) |
| Trend Y-axis minimum is automatic | The axis does not always start at zero |
| Live-service connection not tested | Deferred to deployment; the report has not been published |

### 9.12 Milestone 7: Product Performance (2026-12-10)

New and materially changed functionality only; historical reconciliation suites were not rerun. Model checks are DAX queries against Power BI Desktop at the approved cutoff (Fiscal YTD unless stated).

| Check | Result |
|---|---|
| `60_add_product_metrics.sql`: deploy, then re-run | Passed: 2 rows inserted, then 0; 11 catalog rows |
| Model after full refresh | Passed: no measure errors; 11 catalog rows; 6 trend KPI options; 5 relationships |
| Average Selling Price and Gross Profit per Unit equal the ratio of CY totals | Passed: 340.65 and 49.40 |
| Calc_Comparison applies to the new metrics | Passed: CY, PY and display variance returned (ASP −100.71, −22.8%) |
| Composition warning on the new metrics | Passed: listed for Units Sold, ASP and GP per Unit |
| Product changes add up to total change, 6 periods × 3 channel selections | Passed in all 17 valid contexts; Reseller Daily (no data) correctly blank |
| Change blank when a channel has sales in only one window | Passed: Daily at 2013-02-28, 04-30, 06-30, 07-31. Var is unchanged there |
| Product status counts and amounts vs independent SQL on the warehouse (by product name) | Passed: Both Periods 44, Current Period Only 122 (12,211,762), Prior Period Only 55 (5,425,536) |
| Net Sales Share % under category and channel filters | Passed: the filtered selection totals 100% |
| Top 5 / Bottom 5 | Passed by DAX query: all ten have current-period sales |
| PBIR validation | Passed: 0 errors (schema URLs unreachable, so schema checks skipped) |
| Field references, canvas bounds, interaction targets | Passed: 302 references resolve; none off-canvas or dangling |
| Executive Overview unchanged apart from navigation | Passed by file comparison: visuals differ only by y + 40 and slicer sync groups, plus the navigator |
| Rendering by Desktop screenshot: Executive Overview, Product Performance, three tooltip pages | Passed after recovery (below) |
| Navigator clicks, slicer sync, Reset Filters, cross-filtering, hover tooltips, matrix expand, bar drill-down | Manual checklist completed by the report owner; two issues found (§9.13) |

Performance was not measured or optimized.

**Recovery (2026-12-10).** Saving a Power BI Desktop window that had been open before the new report files were written overwrote all report changes. The model, SQL and documentation changes survived. The report was rebuilt and reloaded, with new page, bookmark and navigator IDs. One defect found in the screenshots, the page navigator rendering vertically and clipped, was fixed. The model and business logic checks above were not repeated because that logic did not change; the PBIR, field-reference, canvas and Executive Overview comparison checks were rerun on the rebuilt report and passed.

### 9.13 Product Performance: fixes after manual validation (2026-12-10)

Corrected functionality only. Query checks use Power BI Desktop at the approved cutoff, Fiscal YTD, against an independent Top 5 / Bottom 5 ranking of `Net Sales Change`.

**1. `StylePresetDefinitionNotFound` (value `None`).** Cause: the growth bar chart and the scatter referenced preset `None`, which the themes define only for tables and matrices. The two references were removed; the scatter layout is otherwise unchanged. Executive Overview had no invalid reference.

**2. Growth contribution chart** now shows the top 5 gains and top 5 declines, using hidden measure `Net Sales Change Contributor` and four helper measures for color and tooltips.

| Check | Result |
|---|---|
| Every style preset reference is defined by a theme | Passed: 39 references, 0 undefined |
| Contributors by subcategory | Passed: 5 gains and 5 declines match; rendered values agree |
| Contributors across all products, within Road Bikes, and with Bikes + Reseller filters | Passed by query: counts and sums match (the filtered case has 3 qualifying members) |
| Drilled state (Road Bikes, product level) rendered | Passed: 5 gains and 5 declines, total 443,833 as queried. Reproduced by temporarily setting the level and filter in the file, then restored; not a mouse click |
| Rendering of Executive Overview and Product Performance by screenshot | Passed |
| PBIR validation | Passed: 0 errors (schema URLs unreachable, so schema checks skipped) |
| Style preset warning no longer shown in the Desktop window | Passed manually (report owner) |
| Mouse-driven drill-down and drill-up on the growth chart | Passed manually (report owner) |

A first version used a visual-level "is not blank" filter. Desktop evaluated it at product level and showed only two bars, so it was replaced by measures that are blank for non-contributors.

### 9.14 Product Performance: Reset Filters correction (2026-12-10)

**Defect.** The saved report had lost the Top 5, Bottom 5 and scatter comparison filters. The bookmark targeted those three visuals without storing their filters, so applying it cleared them, and a later save persisted that state.

**Fix.** The three filters were restored from commit `9d68f0c` and added to the bookmark. All 13 targets are kept: the slicers and the five visuals that hold selections.

| Check | Result |
|---|---|
| Every filter on a bookmark-targeted visual is stored in the bookmark, same definition | Passed: Product Performance 3 of 3; Executive Overview targets have no visual filters |
| Ranking table files identical in content to `9d68f0c`; scatter filter restored with the preset fix kept | Passed |
| PBIR validation | Passed: 0 errors (schema URLs unreachable, so schema checks skipped) |
| Desktop reload | Succeeded |
| Rendering after the fix | **Not verified:** the screenshot timed out |
| Clicking Reset Filters keeps the three filters and clears selections | Passed manually after the schema correction below (report owner) |

**Bookmark schema correction (2026-12-10).** Desktop rejected the corrected bookmark: `isHiddenInViewMode`, copied from the visual filters, is not allowed in bookmark filter state. The earlier validation missed it because the declared bookmark schema (2.2.0) could not be fetched, so the check was skipped. The property was removed from the three bookmark entries; the filter logic and visual files are unchanged.

| Check | Result |
|---|---|
| Copy of the report validated against bookmark schema 2.1.0, before and after | Passed: the same 3 errors reproduced before; 0 errors after |
| All three filters still stored in the bookmark with matching definitions | Passed |
| Report reopened in Desktop | Passed: loaded with no unsaved changes |
| Product Performance rendering by screenshot | Passed: Top 5 and Bottom 5 show five products each; scatter and growth chart render. Replaces the unverified rendering above |
| Clicking Reset Filters keeps the three filters and clears selections | Passed manually (report owner) |

### 9.15 Product Performance: calculation group filter propagation (2026-12-10)

**Defect** (found in manual testing, Fiscal YTD at the approved cutoff). Selecting Bikes in the scatter legend showed matrix Net Sales 94,620,526 instead of 19,310,085, Change +83,179,879, Gross Profit 10,515,097 and margin 11.1%; the trend and KPI comparisons went blank, and the rankings were wrong. The same selection in the Product Category slicer was correct.

**Root cause.** The scatter used base measures with a visual filter `Calc_Comparison[Comparison] = "CY"`, and that filter travelled with its cross-filter selection.

- With `CY` already applied from outside, `CALCULATE ( [Net Sales], Comparison = "CY" )` inside a `… CY` measure does not apply the calculation item again, so it returns all history. Reproduced by query: 94,620,526 and 10,515,097.
- Comparison strips and the trend filter to other items. Their filter combined with `CY` is empty, so they are blank.
- Rewrites that clear `Calc_Comparison` before reapplying `CY` still returned all history.

**Resolution.** The scatter now uses `Net Sales CY`, `Gross Margin % CY`, `Gross Profit CY` and new hidden measures `Units Sold CY` and `Current Product Status`. Its comparison filter was removed from the visual and from the Reset Filters bookmark; it stays a bookmark target and a cross-filter source. Calculation group logic is unchanged.

**Remaining limitation.** The `… CY` measures are still affected by any outside `Comparison = CY` filter, such as one added in the Filters pane. [report-design-standards.md](report-design-standards.md) §12 prohibits it.

| Check | Result |
|---|---|
| Scatter points under old and new definitions: sales, margin, units, gross profit | Passed: 166 products each, no differences |
| No cross-filtering visual on either page uses `Calc_Comparison` | Passed: 8 visuals |
| Filter sent by a legend selection (Bikes), by query | Passed: 19,310,085; +7,869,437; 2,753,762; 14.3%, equal to the slicer; prior-year value and trend present |
| Filter sent by a point selection (Mountain-200 Black, 38), by query | Passed: 1,160,882; +362,963; 278,235; 24.0% |
| Every filter on a bookmark target stored in the bookmark; bookmark schema (2.1.0) | Passed: 2 of 2; 0 errors |
| Report reopened; Product Performance rendering by screenshot | Passed |
| Clicking the scatter legend and a point in Desktop, then Reset Filters | Passed manually (report owner) |

**Final result (2026-12-10): Product Performance is complete.** All manual functional checks passed, including scatter cross-filtering and Reset Filters. The page is not published, and performance was not measured or optimized.

### 9.16 Channel & Territory Performance (2026-12-11)

Implementation of [specs/channel-territory-performance.md](specs/channel-territory-performance.md). **Status: built; DAX, rendering and manual checks are pending.** Power BI Desktop could not be loaded from the command line in this session (the Store build did not open the `.pbip`; the windows it started stayed untitled and were ended), so nothing below that needs the live model has run.

**Changes.** `sql/config/70_add_order_value_metric.sql` (one `config.MetricCatalog` row: Average Order Value, Neutral, scope All, displaced-posting affected, composition sensitive); measures `Average Order Value` (+ variance color, tooltip notes), `Channel Comparability Notes` and `Indicator`, `Sales Share %`, `Profit Value Color`, `Channel Trend Title`, the region-grain `Territory Change Contributor` set (4 hidden measures); field parameter `Param_ChannelTrendKPI`. The existing product contributor measures were not reusable (they hard-code `Dim_Product`), so region-grain equivalents were added. Net Sales Change, Net Sales CY/PY, Gross Profit CY, Gross Margin % CY and the variance measures are reused unchanged.

| Check | Result |
|---|---|
| `70_add_order_value_metric.sql`: deploy, then re-run | Passed: 1 row inserted, then 0 |
| Order numbers are unique across channels (source tables): 27,659 Internet + 3,796 Reseller = 31,455 distinct combined; overlap 0 | Passed, so Orders and Average Order Value are meaningful for the combined channels |
| Each order has exactly one territory in both fact tables (0 orders with more than one) | Passed, so Orders add up across territories |
| Fiscal YTD at the cutoff (Jul to Nov 2013), source SQL: Net Sales Internet 7,824,451, Reseller 14,375,515; Orders 9,943 and 800 (10,743 combined); Average Order Value 786.93, 17,969.39 and 2,066.46 combined | Recorded, expected values for the DAX comparison |
| Same period, source SQL, Net Sales share by region: Southwest 19.46%, Northwest 15.23%, Australia 12.45%, Canada 12.11%, United Kingdom 9.66%, France 9.30%, Germany 7.39%, Central 5.45%, Southeast 4.80%, Northeast 4.14% (10 regions; `NA` has no sales) | Recorded, expected values for `Sales Share %` |
| PBIR validation (`powerbi-report-author validate`, bookmark copy at schema 2.1.0) | Passed: 0 errors; only the known unreachable-schema warning |
| Page interactions: 4 drivers (channel bar, territory table, region bar, gains chart) cross-filter; all other visuals `NoFilter` | Generated; not yet exercised |
| No cross-filtering visual uses `Calc_Comparison` (the economics table, which does, emits no filter) | By construction; confirm in Desktop |

**Pending (needs Desktop):** refresh and DAX reconciliation of Average Order Value, Sales Share % (channel, territory group, country, region, subtotals and grand total, and under channel and region slicer and cross-filter selections), Territory Change Contributor (at most 5 strictly positive and 5 strictly negative), and the CY KPI values against the source values above; rendering review; cross-filter, Reset Filters and slicer-synchronization tests; Average Order Value warnings and neutral color.

**Corrections after first Desktop inspection (2026-12-11).** Desktop refreshed and rendered; the model queries were healthy (combined Average Order Value 2,066.46; channel rows equal the source SQL above).

| Finding | Root cause | Correction |
|---|---|---|
| Channel Economics table missing | The generator derived a visual ID from the source visual, and the economics table and territory table were cloned from the same source, so one overwrote the other | Separate IDs; the table is present on disk (7 value columns) |
| Average Order Value card blank, with its title | The slot-6 background shape (z 27000) sat above the card (25000) and strip (26000) after the Active Customers and Average Order Value slots were swapped | Shape layering swapped (slot 5 shape 27000 below its card 28000; slot 6 shape 24000 below its card 25000); no duplicate z-order on the page |
| Territory table scrollbar, Margin clipped | 7 value columns and a 3-level row header did not fit 600 px | Table widened to 720 px (region bar 380, gains chart 428); no metric removed, no font change |
| Region bar scrollbar; overlapping labels | 10 regions × 2 bars at default spacing; labels on both bars | Category inner padding 15 and outer padding 3; labels on the CY bars only |
| Channel Economics could scroll horizontally | 7 columns in 564 px | Widened to 624 px (channel bar 340) |
| Trend showed "Monthly CY vs PY" over a by-channel current-period chart; subtitle truncated | The shared Trend Type options describe CY vs PY | Trend Type selector removed from this page (the default, monthly, applies; the title says "Monthly by Channel"); KPI selector widened; subtitle shortened |

Technical checks: 38 visuals, folder names equal visual names, no duplicate z-order; every interaction and bookmark target exists; 4 cross-filter sources; PBIR validation 0 errors (also with the bookmark schema at 2.1.0). **Rendering, scrollbar, label, card and interaction checks are pending in Desktop.**

**Calculation corrections after second Desktop inspection (2026-12-11).** Values seen under Fiscal YTD at the cutoff: Channel Economics shares 26.7% and 73.3% (expected 35.2% and 64.8%) and Var % +1,061.4%, +653.1%, +731.2% (expected +209.5%, +34.6%, +68.0%); Average Order Value card 3,491.00 with PY, Variance and Variance % equal to CY; a different date range in the trend when Average Order Value was selected.

| Finding | Root cause | Correction |
|---|---|---|
| Economics shares and Var % wrong | The table carried a visual-level `Calc_Comparison = CY` filter while using `Net Sales CY`, `Sales Share %` and the variance measures. This is the defect recorded in §9.15: with CY applied from outside, `… CY` measures return all history. The wrong shares equal the all-history split (Internet 29.4M, Reseller 80.4M: 26.7% and 73.3%). Page rules (§12 of the design standards) were not applied to a table that does not cross-filter but still uses CY-dependent measures | Filter removed; the table uses explicit measures only (`Net Sales CY`, `Gross Profit CY`, `Gross Margin % CY`, and new `Orders CY` and `Average Order Value CY`) |
| Average Order Value card, strip and trend show all-history values | **Not confirmed.** In the earlier Desktop session the same model returned CY 2,066.46 and PY 6,625.11 by query, and 3,491.00 (the observed value) only without the comparison items. Every item returning the unmodified measure means the metric was not eligible in the calculation group, that is, `Average Order Value` was missing from the loaded `Config_MetricCatalog`. The same cause would explain the changed trend date range. The database row exists (§9.16). Likely cause: a session reopened after "close without saving" used the older cached catalog without a full refresh | No file change possible. A full refresh must be confirmed; if the values stay wrong after it, investigate with queries in the visual filter context |
| Region bar | Custom labels requested | CY bar custom label shows Variance %; PY unlabeled; CY removed from the tooltip (it is the bar); minimum category height lowered for 10 regions |
| Trend KPI slicer | Width and alignment | 208 px, right edge at the chart right edge (1576) |

Technical checks: report validation 0 errors; TMDL folder loads offline (22 tables, 85 measures); no table or chart in the middle and bottom rows carries a `Calc_Comparison` filter. **Not run:** queries in the actual visual filter context (needs the live model). Pending in Desktop after a full refresh: the economics table against the expected values above, the Average Order Value card, strip and trend, the region bar scrollbar and labels.

**Visual refinements (2026-12-11, after the full refresh).** The full refresh resolved the Average Order Value card, strip and trend. **Root cause of those findings (confirmed by the report owner): the reopened session had not been fully refreshed, so the loaded `Config_MetricCatalog` lacked the Average Order Value row.** A change to `config.MetricCatalog` or any other SQL-backed configuration table (rules, events, coverage, cutoff) takes effect in the model only after a **full refresh** of the model in Desktop (and, once published, a dataset refresh): until then, a new metric is not eligible for Calc_Comparison and shows unmodified, all-history values with identical CY, PY and variance cells. Recorded in [sql/deployment/README.md](../sql/deployment/README.md).

| Finding | Root cause | Correction |
|---|---|---|
| Region bar labels still showed CY amounts | The native custom data label (`showDynamicLabels` with a field) was written without a reference example in the authoring tools or in this report, and was not honored. Nothing in the files indicates a schema error, so the cause of the rendering is not established | Replaced by a mechanism the report already relies on (a measure whose dynamic format string carries literal text, as the percentage-point variance does): `Net Sales CY Variance Label` keeps the CY value and displays the Net Sales Variance % text. Applied to the CY series of the channel bar and the region bar; PY unlabeled |
| Region PY bar tooltip showed Prior Year twice and no Current Year | A default bar tooltip shows the hovered series value plus the fields of the Tooltips role; the role listed PY, Variance and Variance % | Both bars use a report-page tooltip (`Tooltip Region Sales`, `Tooltip Channel Sales`, 380 × 112): category, CY, PY, Variance, Var %, once, whichever bar is hovered. Same pattern as the existing KPI tooltip pages |
| Trend AOV channels hard to compare | Internet and Reseller Average Order Value differ about twenty-fold on one scale | Native small multiples by channel with `sharedAxis = false` (independent Y scales), subtitle states it |

Technical checks: report validation 0 errors (also with the bookmark schema at 2.1.0); the model folder loads offline (22 tables, 86 measures); bookmark sorts for the two bars use the label measure; both tooltip pages exist and are in the page order; no Tooltips role fields remain on the bars. **Not run (needs Desktop):** rendering of the variance labels (the dynamic format string cannot be evaluated offline), tooltip content for both bars, small-multiples layout and independent scales, and that the bars keep the CY and PY lengths.

**Trend and header corrections (2026-12-11).** Variance % labels and report-page tooltips passed manual validation and were not changed.

| Finding | Root cause | Correction |
|---|---|---|
| Trend error "Data shapes must contain at least one group or calculation that outputs data" | Sales Channel was in both Legend and Small multiples, which produced an empty data shape | Channel removed from Legend; it remains in Small multiples only. Line color is a single navy (the panel title names the channel); `sharedAxis = false`, the Current Year trend item filter, the field-parameter KPI, the title and subtitle measures and interactions are unchanged. **Rendering untested offline.** If the chart still errors, restore the previous single chart (commit `13b4255` version of the trend visual, Series = Sales Channel, no Small multiples) |
| Page title textbox too narrow (scrollbar) | 400 px was too narrow for "Channel & Territory Performance" at 20 pt | Title 24, 58, 480 × 40; context 516, 62, 920 × 32; Reset unchanged at 1448, 60, 128 × 36. Same geometry on Executive Overview, Product Performance and this page; hidden tooltip pages untouched |

Technical checks: header geometry identical on the three visible pages; no overlap (title ends at 504, context 516 to 1436, Reset from 1448); the context text (at most about 500 px at 15 pt) fits 920 px; report validation 0 errors. **Pending in Desktop:** trend rendering and independent scales, and the three headers.

**Trend formatting (2026-12-11).** After the trend rendered, the small multiples were formatted: layout 2 rows × 1 column (the earlier layout values were written as plain `1` and `2`, not integer literals `1L` and `2L`, and Desktop showed 4 rows; they are integer literals now), panel titles on (Segoe UI Semibold 10 pt, navy, top), month labels 9 pt, container padding 4/2/6/6. Channel is not in Legend. **Line color:** per-channel colors (Internet navy, Reseller blue) were not attempted: without a Legend field a data-point color selector has nothing to bind to, so both panels keep navy as instructed. Independent Y scales: `sharedAxis = false` is set (confirmed in the file); the scales themselves are confirmed only by viewing. Technical checks: report validation 0 errors; only the trend visual file changed (headers, other visuals, tooltips and bookmark untouched). **Pending in Desktop:** 2 × 1 layout, panel titles, month labels and independent scales.

**Desktop save review (2026-12-11).** The report owner corrected the trend Y-axis settings in Desktop and saved; accepted: both channel lines navy, independent scales. Diff against `7ddfecc`, ignoring line endings (Desktop wrote CRLF in about 50 report files; the repository normalizes to LF, so these are not content changes):

| Change | Assessment |
|---|---|
| Trend `valueAxis.scaleToFit = true` added (`sharedAxis = false` kept) | **The change that produced independent Y scales.** Kept; documented in the design standards |
| Trend `Rows` role written before `Y`; filter keys reordered | Serialization order only. Kept |
| `%2AMeasures.tmdl`: `Units Sold CY` and `Current Product Status` moved after the trend title measure; blank lines added | Desktop reordering, no definition changed. **Not committed** (restored to the checkpoint version) to keep unrelated measures untouched |
| `Param_ChannelTrendKPI.tmdl`: trailing blank line | Not committed |
| Nothing else (no layout, header, tooltip, bookmark or page-order change) | — |

Technical checks: report validation 0 errors; layout still 2 rows × 1 column, Channel only in Small multiples, navy fill.

### 9.17 Step 26.1 functional corrections

- Month Ending slicer set to strict single-select with saved selection 2013-11-30 on all three pages (valid: `vw_Param_AsOfDate` row has Is Reporting Cutoff = 1 and Executive Overview Selectable = 1); Reset bookmarks updated. Offline check only (PBIR validate, 0 errors); saved-selection and Reset behavior need confirmation in Desktop.
- Trend converted to one combined line; title measure wording updated (TMDL loads offline; DAX not run offline).
- Bottom-row z-order raised on all three pages; hover behavior needs Desktop confirmation.
- Limitation: the saved date is a fixed value and must be updated if the cutoff changes.

### 9.18 Step 26.3 Latest label and titles

- `Param_AsOfDate[As Of Label]` added in Power Query from `Is Reporting Cutoff` (no SQL change); `[Effective As Of Date]` also treats a filter on the label as a selection. TMDL load and PBIR validation only; DAX results (Latest = 2013-11-30 and historical months resolve to one date; time-intelligence unchanged) need confirmation in Desktop after a full refresh.

### 9.19 Channel & Territory Performance: final manual validation (2026-12-11)

Manual Desktop validation after a full refresh **passed**: the `Latest` Month Ending selection (and historical months), time intelligence, slicer synchronization on all three pages, Reset Filters (restores Latest), visual titles and subtitles, the combined-channel trend, strict single-select Month Ending, and bottom-row layering. Final repository check: PBIR validation 0 errors and TMDL loads (22 tables, 86 measures). Serialization-only changes from the final Desktop save (measure and column reordering, line endings) were discarded. No reconciliation suite was rerun. The page is **complete**; not published.

### 9.20 Step 28.1 Customer Analytics SQL foundation (2026-12-11, localhost, SQL Server 2025, `AdventureWorks_Reporting`)

**Deployed** (authorized): `80_create_customer_threshold.sql` (8 rows), `81_add_customer_metrics.sql` (5 rows), `vw_Dim_Order`, `vw_Fact_CustomerSnapshot`. Re-running both config scripts inserted 0 rows. No existing object, row or view was changed. The `02_create_schemas.sql` inventory guard, `deploy_all.sql` and the runbook now list the new objects; this is an additive change, required so a later full redeployment doesn't stop on the new objects.

**Script:** [100_customer_foundation_validation.sql](../sql/validation/100_customer_foundation_validation.sql). Expected values come from the original warehouse tables by methods different from the views. **Result:** [100_customer_foundation_2026-12-11.txt](../sql/validation/results/100_customer_foundation_2026-12-11.txt), **35 PASS, 0 FAIL, 3 INFO.**

| Area | Tests | Result |
|---|---|---|
| Configuration | CA-CFG-01..05: active bands match the approved values; no gap, overlap or misplaced open end; five metric rows exact; catalog 17 rows | Pass |
| Order grain and keys | CA-ORD-01..07: one entity and date per source order; 31,455 rows = source orders; Order Key unique, parity and encoding correct, no order number in both channels; every `vw_Fact_Sales` Order Key in `vw_Dim_Order` and the reverse; entity and date match source | Pass |
| Sequencing | CA-SEQ-01..07: sequence, prior date and first observed date match a correlated-count recomputation (no window functions); 18,484 + 635 first orders; no gaps or duplicates; first observed date = `DateFirstPurchase`; 53 same-day groups ordered by order number; Order Type counts 19,119 / 8,850 / 3,486; monthly first-observed counts = `DateFirstPurchase` | Pass |
| Historical leakage | CA-LEAK-01: `vw_Dim_Order` rows on or before T equal a recomputation on the source truncated at T (2011-12-31, 2012-12-31, 2013-06-30, cutoff). CA-LEAK-02: no first or prior date after the order date. CA-SNP-05 is also the snapshot leakage test (its expected values use only orders on or before each month-end) | Pass |
| Snapshot | CA-SNP-01..10: 184,651 rows = independent customer × month-end count; unique grain; 35 month-ends from 2011-01-31 to 2013-11-30; no row before a customer's first order, after the cutoff, or for a reseller key; **row-level comparison in both directions** of orders, Net Sales, Gross Profit, first and last order, days since last and first order, territory: 0 differences; at the cutoff 16,836 customers, 24,596 orders, Net Sales 27,438,622.2107, Gross Profit 11,279,091.5902 = source; every month-end's customer and order totals = source; bands and flags = literal approved bounds; no NULLs | Pass |
| Value deciles | CA-DEC-01..03: all 184,651 deciles equal an arithmetic NTILE recomputation (rank by Net Sales To Date descending, then Customer Key); no ordering violations; deciles 1–10 present at every date with sizes differing by at most 1 | Pass |
| Determinism | CA-DET-01: a second evaluation of both views gives identical checksums | Pass |
| INFO | CA-ORD-08: 3,063 Internet orders after the cutoff kept in `vw_Dim_Order` (by design: all transactions retained). CA-DEC-04: 189 tied Net Sales values straddle a decile boundary, broken by Customer Key. CA-DEC-05: decile 1 holds 38.9% of Net Sales to date at the cutoff (1,684 customers) | — |

- **Defect found and fixed during validation:** the first run failed CA-SNP-05 with 418 rows of NULL territory. The territory carry-forward window ran after the coverage filter, so the 14 customers whose only earlier orders fall in December 2010 lost their territory. Carry-forward now runs before the filter, and CA-SNP-10 (no NULLs) was added. The re-run passed.
- **Performance (informal, local):** `vw_Dim_Order` returns 31,455 rows in about 0.1 s; `vw_Fact_CustomerSnapshot` returns 184,651 rows in about 0.3 s.
- **Not tested:** the fail-loudly paths for missing or overlapping thresholds would need a config change to exercise, so they are verified by inspection only. Model, DAX and report checks belong to later steps.
- **Known stale baseline (unrelated, not rerun):** G1 test CFG-03b in `10_reporting_validation.sql` expects 9 metric rows. The catalog has held 12 since Steps 7 and 8, and now 17. Refresh that baseline when G1 is next re-run. *(Fixed in Step 28.2, §9.21.)*

### 9.21 Step 28.2 Customer Analytics semantic model (2026-12-11, Power BI Desktop, localhost)

**Built:**
- **Tables:** `Dim_Order` (31,455 rows), `Fact_CustomerSnapshot` (184,651), `Config_ComparisonRuleMetric` (9), `Config_ComparisonRuleCondition` (2), and the field parameters `Param_CustomerLifecycleMetric` (3 options) and `Param_CustomerValueMetric` (2).
- **Relationships:** three, all single-direction and many-to-one ([architecture.md](architecture.md) §5.5).
- **Measures:** 25 new: 6 flow, 8 explicit CY/PY, 9 snapshot, 2 presentation.
- **Shared calculation item:** `Comparison Message` now honours the optional rule metric lists and window conditions.

The model now has 28 tables, 110 measures and 8 relationships.

**Deployed** (authorized): `82_add_customer_warnings.sql`. It added 3 rules, 9 rule-metric rows and 2 conditions; a re-run inserted 0. This configuration must be deployed together with this model version (see the deployment runbook, step 4i).

**Refresh:** Desktop full refresh, all 28 partitions Ready with no errors, about 21 s in total (`Fact_CustomerSnapshot` about 17 s). Storage: `Fact_CustomerSnapshot` 1.16 MB of data and 0.69 MB of dictionaries, `Dim_Order` 0.11 MB and 0.06 MB, about 2 MB added in all.

**Load defect found and fixed:** Desktop first refused to open the project.
- **Cause:** `isAvailableInMdx: false` on the three new hidden sort-by columns (`Order Type Sort`, `Recency Band Sort`, `Frequency Band Sort`). The engine needs an attribute hierarchy on a sort-by column.
- **Errors seen:** "invalid column ID", then "does not have an attribute hierarchy enabled".
- **Why the offline check missed it:** offline TMDL parsing (MCP `ConnectFolder`) passed, because it checks names, not engine rules.
- **Fix:** I removed the flag from those three columns only; they stay hidden. An audit of all 27 sort-by pairs, 6 group-by pairs and 18 hierarchy levels found no other violation. The new BPA-02 check, [check_model_metadata.ps1](../dax/validation/check_model_metadata.ps1), fails on the pre-fix files and passes on the current and committed models ([result](../sql/validation/results/28_2_model_metadata_check_2026-12-11.txt)).
- **Side changes:** the stale model cache was moved aside and kept outside the repository; this was unrelated. The three sort columns were also moved before the columns they sort.

**Reconciliation:** the independent oracle [101_customer_model_oracle.sql](../sql/validation/101_customer_model_oracle.sql) reads the original warehouse tables only (`FactInternetSales`, `DimSalesTerritory`), with literal windows, bands, decile rule and warning boundaries. The runner [run_customer_model_checks.ps1](../dax/validation/run_customer_model_checks.ps1) compares it with the model. **Result:** [101_customer_model_checks_2026-12-11.txt](../sql/validation/results/101_customer_model_checks_2026-12-11.txt), **892 match, 0 mismatch.**

| Group | Tests | Result |
|---|---|---|
| WIN | CY and PY window dates, calendar MTD, YTD, R12M and fiscal YTD at 2012-12-31, 2013-01-31, 2013-06-30 and 2013-11-30 (13 cases) | 52 / 52 |
| FLOW | Six flow KPIs, CY and PY, every case; plus Australia and United States at the cutoff (calendar YTD) | 180 / 180 |
| ADD | New + Returning = Active Consumers, CY and PY, every case and territory | 30 / 30 |
| EXPL | Explicit `… CY` / `… PY` measures = calculation items | 120 / 120 |
| STAT | Returning Customers and Returning Share status: Not available where PY or CY is blank (every PY window ending before 2012-12-28), otherwise Comparable | 30 / 30 |
| WARN | The three customer warnings fire exactly where the literal rules say, for the six KPIs; none on Active Consumers | 234 / 234 |
| SAME | Customer with two orders on the first observed date (2013-03-29): Active 1, New 1, Returning blank, Orders 2; first observed orders to the cutoff = 16,836 customers | 6 / 6 |
| SNAP | Observed Customers, Inactive Customers, Observed Net Sales and Gross Profit to Date at 2011-01-31, 2012-12-31, 2013-06-30 and 2013-11-30, all territories, Australia and United States. At the cutoff: 16,836 customers, 893 inactive, Net Sales 27,438,622.2107, Gross Profit 11,279,091.5902 | 48 / 48 |
| BAND | Recency and frequency band counts at the four dates; band totals = Observed Customers (at the cutoff: 5,703 / 4,796 / 5,444 / 893 and 10,890 / 4,826 / 1,120) | 38 / 38 |
| DEC | Decile counts, Net Sales and Gross Profit at the cutoff, all customers and Australia. Australia's members keep their global deciles (661 in decile 1, 224 in decile 10) | 62 / 62 |
| SHARE | Net Sales and Gross Profit shares by decile = oracle ratios; each sums to 100% (decile 1: 38.86% of Net Sales, 39.00% of Gross Profit) | 44 / 44 |
| ISO | Snapshot values unchanged by Reporting Period, Calendar Type, `Dim_Date` year or day filters, and the PY, Var, Trend CY and Comparison Message items; by `Dim_Date` year every row and the total equal the single-date value (no summing across months) | 29 / 29 |
| UNSUP | Mid-month date, date before the first snapshot, two dates selected: blank values and the explanatory text. First snapshot 2011-01-31: Inactive is a valid 0 | 17 / 17 |
| PARAM | Field parameter options resolve to the intended measures | 2 / 2 |

- **Tolerance:** 1e-6, except Net Sales per Active Customer at 0.00005 (the G3 amount tolerance). That measure inherits the fixed-decimal (currency) type of Net Sales, so it is exact to 4 decimal places.
- **Decile basis confirmed:** SQL ranks deciles by Net Sales To Date only. The Gross Profit share is reported by Net Sales decile and labelled as such (column `Net Sales Value Decile`).

**Regression (targeted):**

| Check | Result |
|---|---|
| G4 warnings and safeguards, 7,704 cells (the shared Comparison Message changed) | 7,704 / 7,704 each; fired counts identical to the 2026-12-09 baseline ([result](../sql/validation/results/28_2_regression_g4_warnings_2026-12-11.txt)) |
| G5A trend warnings, 20,076 cells | 20,076 / 20,076; fired counts identical ([result](../sql/validation/results/28_2_regression_trend_warnings_2026-12-11.txt)) |
| DAX files 01, 10, 12, 15, 16, 17 against the 2026-12-10 baseline | Every value identical except 4 self-checks ([result](../sql/validation/results/28_2_regression_dax_2026-12-11.txt)) |
| G1 reporting validation, `10_reporting_validation.sql` (config expectations refreshed: CFG-03b, CFG-04b, CFG-05b, CFG-06) | 47 PASS, 0 FAIL |
| Config deployment rehearsal (`71_config_deployment_rehearsal.sh`, now covering 60 to 82 twice each, plus a refusal test for 82) | Pass; rehearsed state = live state except the superseded ASOF-03 test cutoff row (live only, expected) |

The 4 self-checks:
- **SEL-I4:** expected 5 relationships. Step 28.2 adds 3 by design, so the expectation is now 8, and the test covers all six selector tables. It passes after the update.
- **FMT-M1, FMT-M2 and TTL-C2** were already failing before Step 28.2. Their expectations predate later committed work:
  - Gross Margin % has used `#,0.0%` against the catalog's `0.0%` since before this step.
  - `#,0.00` metrics were approved with the Product Performance and Channel & Territory Performance pages (Average Selling Price, Gross Profit per Unit, Average Order Value). That breaks the test's rule that absolute metrics use `#,0`.
  - The title text changed in b260f78.

  Step 28.2 adds the same pattern twice: `Returning Customer Share %` (`#,0.0%`, following Gross Margin %) and the two `#,0.00` customer ratios. These three tests were not changed; refreshing them is a separate follow-up.

**Performance:** the G4 benchmark, cold cache, median of 5 ([result](../sql/validation/results/28_2_g4_benchmark_2026-12-11.txt)), compared with 2026-12-09:
- **Numeric items:** +7% to +22%, which includes drift unrelated to this step.
- **Comparison Message only:** +109 ms on the matrix (159 → 268 ms) and +204 ms on six cards (787 → 991 ms). This is attributable to the per-rule metric-list and condition lookups (14 rules).
- **Grid runtimes:** unchanged (G4 129 s, trends 128 s).

Recorded, not optimized.

**Not tested:**
- Report visuals and interactions (Step 28.3).
- G3 time intelligence and trend value reconciliation were not rerun. Existing measure definitions are unchanged, which is confirmed by an insertion-only TMDL diff and identical DAX regression values.

### 9.21a Customer Analytics report page, offline validation (Step 28.3, 2026-12-11)

Desktop stayed closed; **no visual or interaction has been seen in Desktop.** Screenshot review is deferred to manual validation (Step 28.4).

| Check | Result |
|---|---|
| `powerbi-report-author validate` | 0 errors. Warnings: schema URLs 2.15.0 / 3.4.0 / 2.2.0 unreachable (skipped, pre-existing) |
| Copy with bookmark schema 2.1.0 and new visuals on 2.9.0 | 0 errors |
| Field bindings (106 references on the new page, tooltip pages, bookmark) against the TMDL | 106 resolved, 0 unresolved |
| MCP ConnectFolder parse after adding 15 measures | Loaded, 125 measures; disconnected |
| `check_model_metadata.ps1` | PASS (159 columns, 78 MDX disabled, 83 dependencies) |
| Interactions | 380 explicit pairs, 0 unknown ids; 21 DataFilter (territory table, matrix and value chart), rest NoFilter |
| Reset bookmark | 11 targets, all exist, equal to its visual containers; the button points to it |
| Sync groups | MonthEnding, ReportingPeriod, CalendarType, SalesTerritory once each; no Channel or Category group |
| Tooltips | 7 new hidden tooltip pages (6 KPIs and notes), all bound |
| `Calc_Comparison` use | Only in KPI cards and strips; none in selectable visuals |
| Navigator | Native page navigator; the page is 4th in pageOrder |

Model changes were parsed offline only; they are engine-validated once Desktop opens the model and a refresh succeeds. New-measure values (the three Trend CY measures) have not been reconciled to SQL yet: they apply the existing validated `Current Year` item. Pre-flight: the Desktop-save differences (line endings, two annotations on `Dim_SalesChannel`, blank lines) were reviewed and left uncommitted.

### 9.21b Customer Analytics targeted fixes, offline validation (Step 28.4a, 2026-12-11)

Desktop stayed closed. Nothing below has been seen in Desktop.

| Check | Result |
|---|---|
| Report validation | 0 errors (schema URLs unreachable, skipped, as before) |
| Bindings, interactions, bookmark, sync groups, tooltips (9.21a checks re-run) | 106 bindings resolved; 384 interactions, 0 bad ids; bookmark 11 targets all present; sync groups unchanged; no `Calc_Comparison` on selectable visuals |
| Layout | Headings removed (36 visuals); selectors 48 px, z above charts; matrix, value chart, table at x 24 / 416 / 788, widths 380 / 360 / 788 |
| Selector defaults and display text | Defaults unchanged (field references). Labels: Customers, Net Sales to date, Gross Profit to date; Share of Net Sales, Share of Gross Profit |
| Snapshot isolation | Period and Calendar slicers: NoFilter to matrix and value chart. `check_snapshot_isolation.js`: 11 measures scanned, 0 violations |
| Returning Customers / Returning Share % PY and variance | Definition corrected (0 instead of blank). **Not evaluated**: needs an engine. Expected for YTD 2013: Returning PY 0 with consumers active, Var = CY, Var % blank; Share PY 0.0%. The oracle in `run_customer_model_checks.ps1` already treats PY 0 as "Not meaningful" |
| Metadata check, MCP offline parse | PASS; 125 measures loaded |
| Territory table, no horizontal scroll | Resized and shortened; unverified |
| Reset Filters | Targets unchanged (11, all present); selector defaults unchanged |

Limitation: `[Returning Customers]` changed, so re-run the 28.2 reconciliation (892/892) once Desktop has refreshed the model. Only blank-to-zero cases are expected to change.

### 9.21c Customer Analytics refinements, offline validation (Step 28.4b, 2026-12-12)

Desktop stayed closed. Layout and text are unverified until manual revalidation.

| Check | Result |
|---|---|
| Report validation | 0 errors (unreachable schema URLs skipped, as before) |
| Bindings, interactions, bookmark, tooltips | 106 bindings resolved on the page; 384 interactions unchanged; bookmark 11 targets present; 8 tooltip pages bound (new: Tooltip Customer Value); no `Calc_Comparison` on selectable visuals |
| Selector defaults vs Reset bookmark | Both selectors: page default equals bookmark default (`Observed Customers`, `Observed Net Sales Share %` field references). Display text in the saved selection updated (Customers, Net Sales %) |
| Metadata safeguard | PASS; MCP offline parse loads 126 measures (one added: Customer Value Group Notes) |
| Snapshot isolation scan | 11 measures, 0 violations (the new notes measure uses only snapshot measures) |
| Oracle script | `run_customer_model_checks.ps1` expectations updated to the new labels and "As of Jan 31, 2011" (28.4a labels had been missed); **not re-run** (needs Desktop) |
| Not evaluated | Context text, selector rendering, tooltip text and truncation: need Desktop |

### 9.21d Customer Analytics final refinements, offline validation (Step 28.4c, 2026-12-12)

Desktop stayed closed. Colours, tooltip sizing and cohort values are unverified until manual revalidation.

| Check | Result |
|---|---|
| Report validation | 0 errors (unreachable schema URLs skipped, as before) |
| Geometry | Cohort and territory table: x 808, w 768 (identical); trend x 24 w 772; matrix 24-384, value chart 396-796; gutters 12 px; selectors inside their visual's top-right corner; "Show" labels removed (36 visuals) |
| Bindings | 111 field references on the page resolve; heatmap formatting entries for all three lifecycle options (Customers, Net Sales, Gross Profit) bind `Lifecycle Heatmap Color`; cohort tooltip fields bind the two new measures with distinct names |
| Fixed Net Sales groups | Chart category and sort still `Net Sales Value Decile`; both value metrics keep the same groups |
| Reset bookmark | 11 targets all present; cohort entry updated to `hundredPercentStackedColumnChart`; selector defaults unchanged |
| Interactions | 384 explicit, unchanged; cohort and trend still send no filter; no `Calc_Comparison` on selectable visuals |
| Model safeguards | Metadata check PASS; MCP offline parse loads 130 measures; snapshot isolation scan 14 measures, 0 violations |
| Not evaluated | Heatmap colours and scaling, cohort composition (shares sum to 100% per month, month total equals Active Consumers Trend CY) and tooltip values need the engine; tooltip scrollbar and territory table width need Desktop |

### 9.21e Heatmap correction, z-order and legend, offline validation (Step 28.4d, 2026-12-12)

Desktop stayed closed. **Live DAX validation is pending** (needs Desktop).

| Check | Result |
|---|---|
| Report validation | 0 errors (unreachable schema URLs skipped, as before); 46 visuals, 111 field references resolved, 384 interactions unchanged, bookmark 11 targets present, no `Calc_Comparison` on selectable visuals |
| Selector z-order | z 95000 / 96000 above every other data visual (max 91000), below the navigator (100000); position, size and defaults unchanged |
| Legend geometry | Matrix y 654-890; legend y 900-922, x 30-344, inside the matrix area (x 24-384, to y 932); no overlap with the matrix |
| Metadata safeguard, MCP offline parse | PASS; 130 measures load |
| Snapshot isolation scan | 14 measures, 0 violations |
| **Pending in Desktop** | Run `dax/validation/run_heatmap_checks.ps1 -Port <port>`: distinct colours for each of Customers, Net Sales, Gross Profit (all territories and Australia); highest cell #5B9BE0, lowest #EEF4FC; Customers max 3,946 and min 106; grand total uncoloured. Visual check of the legend and the selectors |

### 9.22 Matrix formatting and geometry, offline validation (Step 28.4e, 2026-12-12)

Desktop stayed closed. Scrollbar behaviour, K/M rendering and contrast are unverified until manual revalidation.

| Check | Result |
|---|---|
| Report validation | 0 errors (unreachable schema URLs skipped, as before); 46 visuals; 111 field references resolved; 384 interactions unchanged; Reset bookmark 11 targets present; no `Calc_Comparison` on selectable visuals |
| Geometry | Matrix 24-404, value chart 416-796, territory table 808-1576; gutters 12 / 12; selectors inside their visuals (right edge 398 and 790, chart edges 404 and 796), z 95000 / 96000; legend 30-376, contiguous steps |
| Matrix formatting | Customers: display units none, 0 decimals; Net Sales and Gross Profit: auto units, 1 decimal; all right-aligned; heatmap fill and dark font bound for all three measures |
| Tooltip | Matrix tooltip page registered (9 tooltip pages) and bound to `Lifecycle Cell Notes` and `Customer Snapshot Context` |
| Metadata safeguard, MCP offline parse | PASS; 131 measures load. Snapshot isolation scan: 15 measures, 0 violations |
| Pending in Desktop | No horizontal scrollbar for Customers, Net Sales and Gross Profit; K/M display; exact values in the tooltip; font contrast on the darkest cell |

### 9.23 Matrix display units, offline validation (Step 28.4f, 2026-12-12)

Desktop was closed for the edits. Rendering is unverified until manual revalidation.

| Check | Result |
|---|---|
| Report validation | 0 errors (unreachable schema URLs skipped, as before); 46 visuals; 111 field references resolved; 384 interactions unchanged; Reset bookmark 11 targets present; no `Calc_Comparison` on selectable visuals |
| Matrix bindings | Heatmap fill and font, and column formatting, bound to Observed Customers, Lifecycle Net Sales and Lifecycle Gross Profit; no leftover references to the old monetary measure names in the matrix |
| Field parameter | Options Customers, Net Sales, Gross Profit map to `[Observed Customers]`, `[Lifecycle Net Sales]`, `[Lifecycle Gross Profit]`; the oracle script expectation in `run_customer_model_checks.ps1` is updated (not re-run) |
| Dynamic format strings | MCP offline parse: both expressions load, state Ready; 133 measures |
| Metadata safeguard, isolation scan | PASS; 17 measures scanned, 0 violations |
| Pending in Desktop | K and M rendering per cell (714K, 2.03M, 11.28M, values below 1,000), no horizontal scrollbar for all three metrics, totals, heatmap colours, tooltip exact values, selector default and Reset |

### 9.24 Dynamic format strings, offline validation (Step 28.4g, 2026-12-12)

Desktop was closed. The strings were **formatted with the .NET custom-format engine** (the same rules reproduced the Desktop error exactly: the old string gave `1,719,521.45M`-style output with literal commas), not with Desktop itself.

| Value | Result |
|---|---|
| 713,741.1 / 250,000 / 473,000 | 714K / 250K / 473K |
| 1,719,521.45 / 4,918,754.74 / 14,867,412.17 / 11,280,000 | 1.72M / 4.92M / 14.87M / 11.28M |
| 999.4 / 999.6 | 999 / 1,000 |
| 999,499 / 999,500 / 999,600 | 999K / 1.00M / 1.00M |
| 0 / -2,030,000 / -714,000 | 0 / -2.03M / -714K |

Also: formats read back from the TMDL file; MCP offline parse (133 measures, both expressions Ready); metadata safeguard PASS; report validation 0 errors; matrix column formatting has Display units None for the three measures. **Pending in Desktop:** actual rendering in the matrix, no horizontal scrollbar for all three metrics, totals, heatmap, tooltip and Reset.

### 9.25 Customer Analytics final validation and completion (Step 28.5, 2026-12-12)

Manual acceptance: the Step 28.4g Desktop check passed 7 of 7. The design is frozen. Live checks ran against the open Desktop model (localhost, refreshed, not saved). INFO.VIEW: **28 tables, 133 measures, 8 relationships**; Approved Reporting Cutoff and Effective As Of Date are 2013-11-30. No refresh was repeated. Oracles read only `AdventureWorksDW2025` original tables.

| # | Check | Script / result file | Result |
|---|---|---|---|
| 1 | Step 28.2 customer measures, including the 28.4a Returning blank-to-zero change. The oracle now expects 0 Returning (and 0 share) where consumers are active and none is returning; New Customers still blank-when-zero. The first run showed exactly 31 expected blank-vs-0 differences (PY Returning, PY Returning Share, the same-day case) and no others | `run_customer_model_checks.ps1`, `results/101_customer_model_checks_2026-12-12.txt` | **PASS 892/892** (WIN 52, FLOW 180, ADD 30, EXPL 120, STAT 30, WARN 234, SAME 6, SNAP 48, BAND 38, DEC 62, SHARE 44, ISO 29, UNSUP 17, PARAM 2) |
| 2 | Trend: New / Returning / Active Consumers Trend CY per month, trailing 12 months, 2013-11-30 and 2013-06-30, all territories and Australia. The populated months are exactly the 12 window months; New + Returning = Active each month | `run_customer_completion_checks.ps1` + `102_customer_completion_oracle.sql`, `results/28_5_customer_completion_checks_2026-12-12.txt` | **PASS** TREND 148, ADD 48 |
| 3 | Customer Mix: Active per month by `Dim_Order[First Observed Year]`; Customer Mix Month Total = month Active; share = cohort / total; shares sum to 100% in every populated month | same | **PASS** COHORT 508 |
| 4 | Customer Concentration: under Net Sales % and Gross Profit %, identical deciles, customer counts, both shares and Net Sales To Date ranges. Both shares sum to 100%. Adjacent deciles do not overlap in Net Sales To Date (membership fixed by Net Sales) | same | **PASS** DEC 252 |
| 5 | Heatmap, Customers / Net Sales / Gross Profit × all territories and Australia (cutoff): every cell colour equals the linear-scale value; highest cell #5B9BE0 and lowest #EEF4FC (Customers: 3,946 and 106); colours darken with value; grand total uncoloured. The earlier "distinct colours = distinct values" check was replaced: near-equal values (4,918,755 and 4,924,705) correctly share one 8-bit colour | `run_heatmap_checks.ps1`, `results/28_4_heatmap_checks_2026-12-12.txt` | **PASS 43/43** |
| 6 | Tooltip notes: `Customer Value Group Notes` populated for every decile under both selections; `Lifecycle Cell Notes` populated for every cell, row and column total and the grand total. Representative text (deciles 1, 5, 10; cell 0–90 days × 3+ orders, row total, column total, grand total) is logged in the result file; its figures match the oracle (e.g. grand total at the cutoff: 16,836 customers, Net Sales 27,438,622, Gross Profit 11,279,092) | same | **PASS** NOTE 150 |
| 7 | Lifecycle cells and totals equal the oracle (customers, Net Sales, Gross Profit to Date); `Lifecycle Net Sales` / `Lifecycle Gross Profit` equal the Observed measures with zero tolerance in every cell and total, under each lifecycle selection; `Lifecycle Selected Value` follows the selection | same | **PASS** CELL 222, LIFE 630 |
| 8 | Metadata safeguard (159 columns, 78 with MDX disabled, 83 dependencies); snapshot isolation (17 measures, 0 violations) | `check_model_metadata.ps1`, `check_snapshot_isolation.js` | **PASS** |

Completion checks total: **1,958 matched, 0 mismatched.**

**Desktop serialization differences.** These were reviewed with `git diff --ignore-space-at-eol`:
- 42 report files (pages, visuals) differ only in line endings and a missing final newline. That is formatting only: Desktop writes them that way.
- `Dim_SalesChannel.tmdl` gained the Desktop annotations `PBI_NavigationStepName` and `PBI_ResultType`, which are Power Query metadata with no semantic effect.
- `Param_ChannelTrendKPI.tmdl` gained a trailing blank line.

Desktop held unsaved changes (the refresh), so no PBIR/TMDL file was edited or reverted. All 44 files are committed as Desktop serializes them, which keeps later Desktop saves from re-creating the differences.

**Deferred:** three stale expectations in the older DAX self-check files, identified earlier, are left for final project cleanup. They do not involve the Customer Analytics measures.

**Customer Analytics is complete.**

### 9.26 Reseller & Sales Force SQL foundation (Step 29.2, 2026-12-12, localhost, SQL Server 2025, `AdventureWorks_Reporting`)

Deployed: `sql/config/83`–`85`, `vw_Fact_Sales`, `vw_Dim_Order`, `vw_Dim_Employee`, `vw_Fact_SalesQuota`, `vw_Fact_ResellerSnapshot`. Source databases read only. Power BI Desktop not opened.

| Check | Result |
|---|---|
| Existing columns of `vw_Fact_Sales` and `vw_Dim_Order`: full ordered export before and after (152,714 lines, SHA-256) | **PASS**, identical |
| `110_reseller_foundation_validation.sql`: configuration, employees, quota, sales rows and totals, reactivation flags, snapshot row-level recomputation and leakage, ownership, value tiers, determinism | **PASS** 29 of 29; 10 informational |
| `111_reseller_boundary_tests.sh` (synthetic rows): status 0/3/4/6/7/12/13 months, ±10% trend, zero and negative sales, exact and crossing tier boundaries, ties, same-date ownership, post-cutoff orders, ±7-day quota tolerance, fail-loud cases | **PASS** 14 of 14 |
| `71_config_deployment_rehearsal.sh` (scripts 83–85 applied twice) | **PASS**, second run inserts 0 |
| Re-run of the two scripts whose expected values changed: `10_reporting_validation.sql`, `100_customer_foundation_validation.sql` | **PASS** 47 and 35, no failures |

Recorded values at the 2013-11-30 cutoff: 635 accounts observed (Current 455, Overdue 16, Lapsed 46, Inactive 118); tiers A 70 accounts (50.3% of T12M sales), B 78 (29.9%), C 345 (19.8%), No sales 142; complete-quarter attainment Jul–Sep 2013 95.0% (Oct–Dec in progress). FY2014 YTD bridge foundation: New 5, Lost Activity 85, Reactivated 12, Growing 317, Declining 127, summing to the Net Sales variance 3,692,809.78 (the DAX bridge is not built).

Findings: quota dates are up to 4 days (not 3, as stated in the design) before the quarter start; sales without a quota 1,444,683; quota currency and basis unresolved ([data-discovery.md](data-discovery.md) §13). Deployment note: the model loads the `config` tables, so its next refresh picks up the new rows; they are inert until measures exist, and both new rules are narrowed to reseller metrics.

### 9.27 Reseller & Sales Force semantic model (Step 29.3, 2026-12-12, Power BI Desktop, localhost)

Model: Dim_Employee, Fact_SalesQuota, Fact_ResellerSnapshot and Param_AccountBridge; Employee Key on Fact_Sales; two reactivation columns on Dim_Order; 6 single-direction relationships; quota, account, snapshot and bridge measures ([metrics.md](metrics.md) §10.1). Oracle: `sql/validation/112_reseller_model_oracle.sql`, which reads only the original DW tables. Step 29.3 adds employee and sales-group flows (FLOWX) and core sales anchors for both channels (CORE2) to it. Customer smoke anchors come from `101_customer_model_oracle.sql`.

**Gates:**
- `check_model_metadata.ps1`: **PASS** (193 columns, 97 with MDX disabled, no violations).
- A fresh Desktop session opened the PBIP. A full refresh of all 32 tables succeeded.
- All work in the Desktop session was queries and refresh only, with no metadata edits. Desktop was not saved because the on-disk TMDL is the source it loaded.

**Live-engine spot checks** (MCP queries, default cutoff 2013-11-30, Fiscal YTD unless stated):

| Check | Result |
|---|---|
| Row counts: employees 18; quota rows 163 totalling 95,714,000; snapshot rows 14,083; Fact_Sales rows without an employee 0; reactivation orders 60 | **PASS** |
| Latest complete quarter: quota 8,051,000, eligible sales 7,644,679.64, attainment **94.95%** (anchor ~95%); PY 98.33% | **PASS** |
| Snapshot: observed 635; at-risk 62 = Overdue 16 + Lapsed 46 | **PASS** (Current 455 and Inactive 118 are covered by the targeted status check below) |
| Reseller Net Sales variance **3,692,809.78** (anchor 3,692,810). Bridge total equals CY 14,375,515.27. Each class (accounts and value) equals the oracle exactly. | **PASS** |
| Coverage suppression, 2012-03-31 R12M: CY quota 25,982,000; PY blank; Var Display "N/A"; Status "Not available"; note explains 1 vs 4 quarters | **PASS** |
| In-progress quarter Q4 2013: full quota 10,359,000, sales to date 6,730,835.64, "In progress: 2 of 3 months", no attainment. As Of 2013-10-15 gives sales 0 and "0 of 3 months". The displaced-posting note appears on Q3 2011. | **PASS** |
| Calculation items apply to nested catalog measures. Quota and bridge per-quarter logic therefore uses `SUM('Fact_Sales'[Sales Amount])`. | Confirmed |

**Targeted runner** `dax/validation/run_reseller_targeted_checks.ps1`: 34 grouped queries, 60 s watchdog ([T1–T7](../sql/validation/results/29_3_targeted_t1_t7_2026-12-12.txt), [T2/T5 re-run](../sql/validation/results/29_3_targeted_t2_t5_rerun_2026-12-12.txt), [T0 smoke](../sql/validation/results/29_3_targeted_t0_smoke_2026-12-12.txt)):

| Group | Scope | Result |
|---|---|---|
| T0 smoke | Engine responds. A 400M-step loop with a 5 s limit was cancelled by the client watchdog at 5.1 s. The engine responded immediately afterwards, with no orphaned server command. | **PASS** 5/5 |
| QUOTA | Quota CY/PY, eligible sales, attainment, variance, complete quarters and quarters meeting quota: all employees (8 cases), each sales group (8 cases), each of 17 employees (2013-11-30 FYTD, 2012-03-31 R12M); no quota outside the quota population | **PASS** 662/662 |
| FLOW | Active, new, returning and reactivated accounts CY/PY per employee and sales group (2 cases); New + Returning = Active | **PASS** 382/382 |
| ACC | Accounts Served and Net Sales per Account CY per employee and group; the matrix total is the distinct 461 and the employee rows sum to more | **PASS** 42/42 after the tolerance fix below |
| GUARD | Product, territory, business type, order type, snapshot status and Internet channel blank all quota measures with a note, while Net Sales is kept. The Reseller channel and a sales group keep the oracle quota. On a product × business type visual axis, quota is blank on every row. | **PASS** 73/73 |
| BRIDGE / RECON / MOVE | Employee 283, United States and Warehouse (FY2014 YTD), plus employee 283 at FY2013 H1 (transfer case: 23 lost to another rep, 27 moved in). Classes, Prior Year and totals match the oracle, and classes sum exactly to the Net Sales variance. The representative note appears only under the employee filter. | **PASS** 60 + 8 + 8 |
| SNAP / SNAPCAT | Totals, status counts, tier counts, tier sales and shares (sum = 1) at 2013-11-30 and 2012-11-30 | **PASS** 12 + 30 after the runner fix below |
| OWNER / FIXED | Observed accounts, at-risk and T12M for each of 17 observed owners; owner × status; owners sum to 635. Tier membership is fixed under owner, Warehouse and United States filters. | **PASS** 107 + 22 |
| ISO | Snapshot results identical for every reporting period × calendar type at 2013-11-30, and under the CY/PY/Var items and a Dim_Date filter | **PASS** 57/57 |
| CORE | Net Sales, Gross Profit, Orders and Units Sold CY/PY by channel and in total | **PASS** 24/24 |
| CUST | Customer Analytics flows (2013-11-30 Calendar YTD), snapshot totals and 10 decile counts | **PASS** 23/23 |

**Total: 1,508 of 1,510 on the first run.** Two mismatches came from the runner, not the model. T2 and T5 were re-run after fixing them: **595 of 595**.
- **Net Sales per Account (employee 290):** 12,249.8708 against 12,249.87075. The measure returns a 4-decimal Currency value, and the tolerance was 0.00005. The tolerance is now 0.0001.
- **At-Risk Year Earlier, 2012-11-30:** the oracle emits this value only for its own snapshot months, so the missing key was read as blank. Independent SQL on FactResellerSales gives 11 at-risk accounts at 2011-11-30, which equals the model.

**Performance** (warm engine):
- Grouped quota queries: 4–6.4 s for 8 cases or 17 employees.
- Supported-context quota rows: about 2.5 s, dominated by Quota Notes and comparison text.
- Everything else: 1.3 s or less.
- No query approached the 60 s limit. No production DAX was changed.

**Runner history:** the full `run_reseller_model_checks.ps1` sweep (381 single-context queries) was abandoned.
- Run 1 hung at the 3,600 s XMLA timeout. A customer runner was running at the same time.
- Run 2 stopped on a null-array lookup (the subtotal row key).
- Run 3 recorded one query error after 319 s and wrote nothing, because results were written only at the end.
- The run-3 query completed in 9.4 s with correct values when isolated, so the slowdown was engine contention or cold cache, not a DAX defect.
- That runner now logs progress incrementally and accepts `-Sections` and `-Cases`.

**Not tested:**
- Report visuals and interactions (Step 29.4).
- The full Customer Analytics regression suite (replaced by the CUST and CORE smoke tests) and G3/G5 regression suites. Existing measure definitions are unchanged: the TMDL diff of `*Measures.tmdl` is insertion-only apart from one serializer line reflow.
- Bridge under business-type and territory filters at historical cases, beyond the FY2014 YTD case.
- Zero or negative order totals and quota rows without sales do not occur in the data (CORE: 0 and 0). Their handling is verified by design and in the Step 29.2 synthetic tests only.
- Quota currency and revenue basis remain unconfirmed. The warning is retained.

### 9.28 Reseller & Sales Force report page construction (Step 29.4, 2026-12-13, Power BI Desktop, localhost)

Page, 9 hidden tooltip pages and a Reset Filters bookmark built from scripted PBIR. Model: 9 measures added (metrics.md §10.1), insertion-only TMDL change. Construction checks only; Step 29.3 suites not repeated. Manual validation pending.

**Offline gates:** `powerbi-report-author validate` 0 errors (warnings: unreachable schema URLs only); bookmark copy at schema 2.1.0 0 errors; all field references resolve; `check_model_metadata.ps1` **PASS** (193 columns, 97 MDX disabled).

**Live checks** (Desktop after refresh; default Latest = 2013-11-30, Fiscal YTD, Reseller; not saved):

| Check | Result |
|---|---|
| KPIs: Net Sales 14,375,515 (PY 10,682,705), Active 461, quota 8,051,000, eligible 7,644,680, attainment 94.95% (PY 98.33%, strip −3.4 pp red), at-risk 62 | **PASS** (§9.27 anchors) |
| At-Risk Accounts Change −1 (year earlier 63), green | **PASS** |
| Trailing window CY2012 Q1–CY2013 Q4; Q4 in progress (quota 10,359,000, sales 6,730,836, no attainment) | **PASS** |
| Scorecard row and quarterly chart agree under one representative (Linda Mitchell, Q3 2013: 894,000 / 964,509 / 107.9%) | **PASS** |
| Bridge: Prior Year + classes = Total (14,375,515) | **PASS** |
| Value tiers: A/B/C/No sales 70/78/345/142, shares sum to 1, total 635 | **PASS** |

**Construction defects fixed:** a column projection with `"active": true` in a `tableEx` shows only that field (Value Tiers showed only Tier); a combo chart with the secondary axis hidden plotted attainment on the primary axis with its display units ("0.0M%").

**Performance** (warm engine, while Desktop rendered): scorecard query 5.8 s; KPI set 4.6 s; quarter and tier queries under 0.6 s. The Quota Attainment % strip (PY, Variance and the variance color through `Calc_Comparison`) took **11.3 s**, formula-engine bound, in Step 29.3 measures. No production DAX changed; follow-up candidate.

**Not tested:** Reset Filters click-through, slicer synchronization across pages, tooltip rendering for every visual and non-default contexts (manual validation).

### 9.29 Reseller & Sales Force manual validation and final refinements (Step 29.5, 2026-12-13)

**Manual validation (user, Power BI Desktop, not saved): 49 of 50 checks passed.** KPIs, analytical visuals, cross-filtering, snapshot behavior, quota guards, slicers and synchronization, tooltips, Reset Filters, navigation and report responsiveness passed. Responsiveness was accepted by the user. The open check: Account Value Tiers scrolled horizontally.

**Refinements (PBIR only; no SQL or TMDL change):**
- Account Value Tiers: headers Tier, Accounts, Net Sales, Share %, GP, GM %; explicit widths 60, 60, 74, 58, 62, 54 (368 of about 396 px), font unchanged (9 pt); loss coloring and interactions unchanged. Full T12M metric names in Tooltip Value Tier.
- Tooltip alignment convention (report-design-standards §9) applied to the numeric tables of the reseller tooltip pages (At-Risk Accounts, Rep Scorecard, Quota Quarter, Account Bridge, Value Tier); the other four reseller tooltip pages hold text tables only.

**Offline checks:** `powerbi-report-author validate` 0 errors (warnings: unreachable schema URLs only); field references resolve; only the tier table and tooltip visuals changed. Rendering awaits final visual confirmation.

**Performance observation retained:** the Quota Attainment % strip query measured 11.3 s (§9.28). Responsiveness accepted; DAX optimization deferred.

### 9.30 Reseller & Sales Force Analytics completion (Step 29.5, 2026-12-13)

**Final visual confirmation (user, Power BI Desktop, after refresh): 10 of 10 passed.** The one failure of the original manual validation (49 of 50: Account Value Tiers horizontal scrolling) is resolved by the §9.29 refinements. All material analytical, functional, interaction, formatting and responsiveness checks pass. **Page complete.**

**Desktop save:** the session that was saved started after the last external PBIR write (08:56:47 versus 08:55:32), so saving could not discard external edits. The save persisted the refreshed local data cache. Desktop's rewrites of PBIR and TMDL files were compared against a pre-save hash snapshot and reviewed before commit.

**Post-save review (2026-12-13):** 73 files changed, 0 added, 0 deleted; Desktop closed, `.pbi/cache.abf` (gitignored, not committed) updated. The pre-save PBIR was regenerated from the deterministic page builder (hashes identical to the snapshot) and compared semantically to the saved files:
- 71 report files: formatting only (whitespace, line endings, property order); no content change.
- Scorecard: visualContainer schema 2.9.0 to 2.15.0, and the default `isCollapsed: false` on the Sales Group level omitted. Expand-all state (both levels pinned) unchanged. Accepted.
- Account Value Tiers table: schema 2.9.0 to 2.15.0 (accepted), and **Auto-size column width turned on**, contrary to the §9.29 design. **Corrected to off**; the six explicit widths (60, 60, 74, 58, 62, 54) were retained. The corrected table matches the approved build apart from the schema version.
- TMDL: the nine Step 29.4 measures are unchanged. The three Customer Analytics `Trend CY` measures moved position within `*Measures` with identical definitions. `PBI_QueryOrder` gained Dim_Employee, Fact_SalesQuota and Fact_ResellerSnapshot, and five date columns gained `UnderlyingDateTimeDataType = Date` (two in Fact_ResellerSnapshot, three in Fact_SalesQuota). This is Desktop metadata with no semantic effect. Accepted.
- `diagramLayout.json` rewritten and excluded from the commit, as before.

Targeted offline validation after the correction: report validation 0 errors (3 warnings: online schemas unreachable); metadata safeguard PASS. Desktop was not reopened; earlier suites were not repeated.

**Retained limitations:** quota revenue and currency basis unconfirmed (warning shown); account ownership inferred from the latest order; the final source quarter (Q4 2013) is incomplete; native waterfall presentation (Prior Year bar colored as an increase, end bar labelled "Total"); Quota Attainment % strip 11.3 s (§9.28), accepted, optimization deferred.

**Deferred:** the tooltip alignment standard (report-design-standards §9) is applied to earlier pages in the Corporate Branding & Visual Consistency phase.

**Final model:** 32 tables, 181 measures, 14 relationships.

### 9.31 Corporate identity and header (Step 31.2, 2026-12-13)

**Scope (PBIR and assets only; no SQL, DAX, TMDL or theme change):** Alpine Corporate logo assets in `assets/branding/`; one shared registered SVG (`adventureworks-mark1797193456608.svg`, type `Image`); on each of the five pages a white header band, logo image and "AdventureWorks" wordmark; page navigator moved to 272, 8, 1304 × 32, z 100000 on every page, with default `#F4F6F9` and hover `#E1E5EB` states added. Design in report-design-standards §2 and §4.

**Offline checks before Desktop:** `powerbi-report-author validate` 0 errors (3 warnings: online schemas unreachable). The `report.json` registration was schema-checked on a copy pointed at 3.3.0: it passed, and the only error was the existing `linguisticSchemaSyncVersion` property, which 3.3.0 does not define. No duplicate visual IDs introduced. Hashes against `32af0cd`: only `report.json` and the five navigators changed; every analytical visual, bookmark, filter, theme, TMDL and SQL file byte-identical.

**Manual validation (user, Power BI Desktop): 22 of 22 checks passed:** report loading 3/3, corporate branding 5/5, native page navigation 5/5, page-by-page visual consistency 5/5, functional preservation 4/4.

**Desktop save and post-save review.** Before saving, the user reset filters on all five pages, confirmed Month Ending = Latest and returned to Executive Overview. Pre-save hashes (542 files) and a full snapshot of the report and model definitions were captured. After the save: 8 files changed, 0 added, 0 removed.
- **Branding survived the save intact:** the 15 header visuals, 5 navigators and registered SVG were byte-identical.
- `report.json`: property and resource-item order only; semantically identical to `32af0cd` apart from the image registration. Accepted.
- **Seven unrelated visual files changed and were restored in full from the pre-save snapshot** (they now match their pre-save hashes and `32af0cd`):
  - Account Value Tiers table: Auto-size column width turned on; the same rewrite was corrected in §9.30.
  - Tooltip Gross Profit, both tables: Auto-size column width turned on.
  - Sales Representative Scorecard: saved expand/collapse state removed and the Representative level set inactive.
  - Customer Concentration: decile sort removed; value label "Share of observed value" became "Net Sales %".
  - Monthly Active Consumers and Customer Mix: Month Year (ascending) sort removed; property reordering and schema 2.9.0 to 2.15.0.
- The cause is not verified: Desktop serialization, interactions during manual validation, or both. Reset Filters does not necessarily restore authored visual configuration (sorting, column widths, labels, matrix expand/collapse state): its bookmark stores data state for selected visuals only (report-design-standards §11).

**After restoration:** report validation 0 errors (3 warnings: online schemas unreachable); bookmarks, slicers, page and visual filters, interactions and saved start page (Executive Overview) unchanged; SQL, DAX, TMDL and theme unchanged. Desktop was not reopened; reconciliation suites were not repeated.

**Retained limitation:** the restored files were not re-rendered after restoration. They are byte-identical to the state the user validated, so no visual change is expected.

**Step 31.2 complete.**

### 9.32 Report-wide visual consistency (Step 31.3, 2026-12-13)

**Scope (PBIR only; no SQL, DAX, TMDL, theme, branding, bookmark, filter, interaction, sort or label change):**
- Smoothed interpolation (`lineChartType` smooth, `interpolationSmooth` monotoneX) on the three historical trend charts: Executive Overview, Product Performance, Channel & Territory. The Reseller quarterly quota combo chart stays linear (intentional exception).
- Conditional font colors extended to totals and subtotals (`matchingOption` 1 to 0) on 14 rules: Channel Performance 3, Sales Territory Performance 4, Product matrix 2 (Net Sales Change, Var %), Sales Representative Scorecard 3, Account Value Tiers 2. Aggregate validity was established from the DAX before the change: Variance Direction evaluates Var at any level; `Quota Attainment %` is a ratio of sums, never an average of ratios; Net Sales Change, Gross Profit CY and Account Gross Profit T12M are additive; no color measure uses a row-only guard. The Product GM % Change rule and the Customer heatmap totals were left unchanged.
- Tooltip alignment standard (report-design-standards §9) applied to Tooltip Channel Sales and Tooltip Region Sales.

**Offline checks:** `powerbi-report-author validate` 0 errors (3 warnings: online schemas unreachable); a copy with the edited 2.15.0 visuals pointed at 2.9.0 also validated with 0 errors. Property-level diffs contained only the intended changes; all other files were byte-identical to `221bf45`.

**Manual validation (user, Power BI Desktop): 26 of 27 checks passed.** Passed: the three smoothed trends, the linear quota chart, all 14 total-coloring rules, the existing Product GM % Change formatting, analytical table readability, no unwanted horizontal scrollbars, Account Value Tiers explicit widths, uncolored Customer heatmap totals. **Failed:** the Channel Sales and Region Sales tooltips wrapped and did not show all values.

**Tooltip remediation.** Cause: the first build used 68 px numeric columns with value word-wrap on. After cell padding, values such as `+8,989,492` (about 59–67 px at 9 pt) wrapped and were clipped in the 100 px table, and "United Kingdom" wrapped in a 76 px label column. Fix, identical on both tooltips:

| Setting | First build | Final |
|---|---|---|
| Canvas | 380 × 112 | 476 × 112 |
| Table | 364 × 100 at x 8 | 460 × 100 at x 8 |
| Label / CY / PY / Variance / Var % | 76 / 68 / 68 / 68 / 68 | 104 / 88 / 88 / 88 / 76 |
| Auto-size; header wrap; value wrap | off; on; on | off; on; **off** |

Numeric values stay centered, labels left-aligned; measures, formats, colors, filters and tooltip context unchanged. Only the two tooltip pages and their table visuals changed during remediation; report validation 0 errors.

**Targeted revalidation (user, Power BI Desktop): 10 of 10 passed.** Both tooltips correct, larger reporting-period values fit, numbers centered and fully visible, no unwanted wrapping, clipping or tooltip scrolling. **All 27 original requirements are satisfied.**

**Desktop was closed without saving** after both validation rounds. The final check found no Desktop save changes: only the 12 intended PBIR files and the standards document differ from `221bf45`. Branding, navigation, bookmarks, filters, interactions, sorts, unrelated visuals, the theme, SQL, DAX and TMDL are unchanged. Reconciliation suites were not repeated.

**Accepted exceptions:** smaller table fonts retained as space-saving exceptions (report-design-standards §3); visual spacing of 12 px versus 16 px between pages is left as is.

**Step 31.3 complete.**

### 9.33 Final visual validation and portfolio screenshots (Step 31.4, 2026-12-13)

**Final visual validation (user, Power BI Desktop): 10 of 10 checks passed.** All five analytical pages are visually approved; no presentation defect is outstanding. Desktop was closed without saving.

**Screenshot capture.** The automated method was tested first on Executive Overview, in a scratch folder only (`powerbi-report-author preview --host desktop --screenshot`):
- Scale 2 is a genuine re-render, not an upscale: only 21.6% of 2 × 2 pixel blocks were identical (nearest-neighbour upscaling gives about 100%), 1.7% of pixels matched a bilinear midpoint, and the image had more distinct colours than scale 1.
- It captures the whole Desktop window as currently rendered: gray margins, the collapsed Filters strip, and any selection handles or hover icons. Its page size follows the window and zoom; at one window size the page was 1 px taller than the visible area.
- In two consecutive captures in a fresh Desktop session, a thin navy outline was drawn around the header band. The band's outline and border are off in the PBIR, so Desktop draws it. It could not be cropped without cutting the header.

The final set was therefore **captured manually** from the Desktop canvas after Desktop was closed and reopened without saving. No image was resized, resampled or retouched.

| File (`assets/screenshots/`) | Dimensions | Size (bytes) | Page tab selected |
|---|---|---|---|
| `executive-overview.png` | 2328 × 1368 | 261,380 | Executive Overview |
| `product-performance.png` | 2328 × 1368 | 279,649 | Product Performance |
| `channel-territory-performance.png` | 2328 × 1368 | 241,892 | Channel & Territory Performance |
| `customer-analytics.png` | 2328 × 1368 | 226,722 | Customer Analytics |
| `reseller-sales-force-analytics.png` | 2328 × 1368 | 259,178 | Reseller & Sales Force Analytics |

All five are valid 8-bit RGBA PNGs (lossless) with identical dimensions. They are 1.455 times the 1600 × 940 target, at aspect 1.7018 against 1.7021. Inspection confirmed on every page: complete branding (logo, wordmark, navigator), the correct selected tab, Month Ending *Latest*, YTD, Fiscal, *As of November 30, 2013*, approved default slicers, all visuals present, no Filters pane, no selection handles, no hover icons, no tooltip overlays.

**Edge findings (pixel analysis, not retouched):**
- About 1 px of Desktop surround at the outer edges: a gray column at the left and right, a short dark segment (x 1082–1258) in the top row, and faint marks in the bottom row.
- On all five pages, the same thin navy outline around the 1600 × 48 header band as in the automated test. Desktop renders it; it is not authored.
- `product-performance.png` and `reseller-sales-force-analytics.png` only: a 2 px near-black frame (RGB 16,16,16) around the full image. It is probably the Desktop canvas focus outline or the capture selection border. The other three images do not have it.

**Accepted (user, 2026-12-13):** all five screenshots are accepted as captured. The edge differences above, including the 2 px frame on Product Performance and Reseller & Sales Force Analytics, are an accepted limitation of the portfolio screenshots, not report defects. The images are not to be recaptured, cropped, resized or retouched.

**Post-session hash verification** against the Step 31.4 pre-flight baseline (544 tracked files, `b966e77`):
- 543 of 544 files are unchanged. The only difference is `executive-overview.png`, which was intentionally replaced; the other four screenshots are new files.
- All 18 high-risk watch-list files are unchanged.
- A recursive comparison with the pre-save report and model definition snapshots found no difference apart from the local, ignored `.pbi` cache folder.
- PBIR, TMDL, SQL, DAX, the theme and the branding assets are unchanged. Desktop was not running at verification.

**PBIR validation:** `powerbi-report-author validate`: 0 errors, 3 warnings (online schemas unreachable). Reconciliation suites were not repeated.

**Step 31.4 complete; Step 31 (Corporate Branding & Visual Consistency) complete.**

### 9.34 Measure Killer audit and dependency review (Step 32.1, 2026-12-13, read-only)

**Method.** Measure Killer 3.0.2 scanned the live Desktop model (`localhost`, 2026-12-13). Its five exports (object-level, unused columns, table-level, model and report best practices) were compared with the committed TMDL and PBIR at `bc1f198` by static inspection. No file was modified, Desktop was not opened, and no reconciliation suite was repeated.

| Check | Result |
|---|---|
| Inventory: Measure Killer against TMDL | **Match:** 32 tables, 181 measures, 193 columns (including 18 field parameter columns), 5 hierarchies, 14 relationships, 0 calculated columns. Measure Killer's per-table column counts include hierarchies |
| Metadata coverage | Every table, column and measure has a description (the 5 hierarchies have none); all 181 measures have a display folder; 98 have a static format string, 2 a dynamic one, and 81 return text or Boolean values |
| Unused and used-by-unused objects (63) | Each was checked against DAX (measures, calculation items, format-string expressions, calculated tables), sort-by columns, hierarchy levels, field-parameter group-by columns, relationships, M partitions, every PBIR file (visuals, filters, bookmarks, tooltips, conditional formatting), SQL config scripts and the documentation. The PBIR search was first confirmed on known-used fields. All 18 used-by-unused objects are explained by hierarchy levels, sort helpers of retained attributes, and `Is Inactive` feeding `Inactive Customers` |
| Dependencies Measure Killer cannot see | Returning and Reactivated Accounts are registered in `config.MetricCatalog` and matched by name; `Param_AsOfDate[Is Reporting Cutoff]` is used by the Power Query `As Of Label` step |
| `Calc_Comparison` "circular reference" | **Not a defect.** The item-to-item call graph is acyclic; the only self-references are in the `formatStringDefinition` of `Var` and `Trend Var`, which evaluate the item's value, not its format ([architecture.md](architecture.md) §11.1) |
| Format strings on 72 measures | **False positive:** all 72 return text (44 concatenated or `FORMAT` text, 23 hex colours, 3 `SELECTEDVALUE` labels, 2 literal text) |
| `DIVIDE` on 4 measures | **False positive:** each divides by a constant (`/ 3` for quarters, `/ 16` for hex digits) |

**Decision (user, 2026-12-13):** every model object is retained; Step 32.2 is skipped; best-practice findings are not remediated only to improve tool ratings; optional improvements are deferred to Step 37. Retention record: [architecture.md](architecture.md) §11.1. Accepted exceptions: §10.

**Limitations.** Static inspection cannot see name-based references held in data, external consumers (other thin reports, Analyze in Excel, the Service after publication) or actual self-service use. Storage figures are Measure Killer's per-column estimates, not measured savings.

**Step 32.1 complete; Step 32.2 skipped.**

### 9.35 Model object visibility (Step 32.3, 2026-12-13, offline)

**Change.** `isHidden` set on 6 field-parameter tables and 69 measures, exactly as approved ([architecture.md](architecture.md) §11.2). Power BI Desktop was closed throughout (no `PBIDesktop` process), and was not opened, refreshed or saved.

**Method.**
1. A SHA-256 baseline of every model and report file (371 files) was captured.
2. `powerbi-modeling-mcp` loaded a scratch copy of the TMDL folder. Before any change, an unmodified export was **byte-identical** to the project (37 files, line endings included), so the serializer adds no differences of its own.
3. The 75 `isHidden` updates were applied in MCP on the scratch copy and exported. The diff against the project contained only 75 added `isHidden` lines (6 at table level, 69 at measure level), no removed line and no other change, in 7 files.
4. Those 7 MCP-serialized files were copied into the project.

| Check | Result |
|---|---|
| Changed files (hash comparison with the baseline) | **7 of 371:** `%2AMeasures.tmdl` (+69 lines) and the six field-parameter table files (+1 line each). 0 deletions. **0 PBIR files changed**; `diagramLayout.json` untouched |
| Inventory (before → after) | Tables 32 → 32 (visible 24 → **18**, hidden 8 → **14**); measures 181 → 181 (visible 154 → **85**, hidden 27 → **96**); columns 193 (127 hidden, unchanged); hierarchies 5; relationships 14; calculation items 23 (file unchanged) |
| `isAvailableInMdx: false` | 97 at `HEAD`, 97 after: unchanged |
| `dax/validation/check_model_metadata.ps1` | **PASS:** 193 columns, 97 MDX disabled, 91 dependencies checked, no violations |
| Offline parse of the project folder (MCP `ConnectFolder`) | Loads: 32 tables, 181 measures, 14 relationships |
| PBIR references | All 184 unique field references (627 in total) resolve to existing model objects; 0 unresolved. 89 reference hidden objects, 67 of them hidden in this step; existing bindings to hidden fields already worked before |

**Display folders (same day, same method).** `displayFolder` changed on the 26 approved measures, all from `Presentation` ([architecture.md](architecture.md) §11.2). A new scratch copy round-tripped byte-identically before the change. The MCP export then differed from the project in `%2AMeasures.tmdl` only: 26 `displayFolder: Presentation` lines replaced (Customers 14, Quota 5, Sales 4, Profitability 2, Volume 1).

| Check | Result |
|---|---|
| Changed files in this pass (hash comparison) | 1 of 371 (`%2AMeasures.tmdl`); 0 PBIR |
| Measure comparison, before → after (181 matched by name) | 26 folder changes, every one to its approved folder; 0 visibility changes; 0 format-string changes; no other measure's folder changed |
| Folder inventory, total (visible) | Sales 6 (6) → 10 (10); Profitability 4 (4) → 6 (6); Volume 2 (2) → 3 (3); Customers 8 (8) → 22 (22); Quota 8 (8) → 13 (13); **Presentation 83 (26) → 57 (0)**; Accounts 6 (6), Account Snapshot 11 (10), Account Bridge 3 (2), Customer Snapshot 13 (8), Reporting Date 5 (5), Display 6 (0), Internal 26 (0) unchanged |
| **Cumulative model diff against `HEAD`** | Only 75 added `isHidden` lines (6 table, 69 measure) and 26 `displayFolder` changes, in 7 TMDL files. No other model or report file differs |
| `check_model_metadata.ps1` | **PASS:** 193 columns, 97 MDX disabled, 91 dependencies, no violations; `isAvailableInMdx: false` 97 at `HEAD` and 97 now |
| Inventory | 32 tables (18 visible, 14 hidden); 181 measures (85 visible, 96 hidden); 193 columns; 5 hierarchies; 14 relationships; 23 calculation items (corrected baseline; the earlier "26" was a counting error) |
| PBIR references | 184 unique, 0 unresolved |
| Offline parse (MCP `ConnectFolder`) | Loads: 32 tables, 181 measures, 14 relationships |

**Desktop validation pending:** the engine has not loaded these changes. Per CLAUDE.md, a model change is engine-validated only after Desktop opens the project and a refresh succeeds; that check and the page, slicer, bookmark and tooltip regression belong to Step 32.6.

**Step 32.3 implemented and offline validated (visibility and display folders); Desktop validation pending.**

**Desktop functional validation (user, 2026-12-13): 35 of 35 manual checks passed.** The blank relative variance (Var %) for Gross Margin % in the Executive Overview matrix is intentional: Gross Margin % has no relative variance by design ([metrics.md](metrics.md) §7; `Supports Relative Variance` = False). **Step 32.3 complete.**

### 9.36 Model View organization and Desktop save restoration (Step 32.4, 2026-12-13)

**Layout.** The user arranged all 32 tables in the default **All tables** layout in Desktop from a blueprint, saved, closed Desktop and accepted the layout ([architecture.md](architecture.md) §11.3). The saved `diagramLayout.json` holds 1 layout (selected and default: All tables) with 32 table nodes: none missing, none duplicated, every lineage tag matching the TMDL. Collapsed state persists (each node stores its expanded height). No paths, user names, hosts or credentials.

**Desktop save side effects.** No pre-save snapshot was captured, so the save was compared with the committed `6c93d73` (equivalent: the working tree was clean when Desktop opened). TMDL: **0 files changed.** PBIR: 9 files changed. Each was compared as parsed JSON with sorted keys:

| Visual (page) | Change made by the save | Classification |
|---|---|---|
| Sales Representative Scorecard (Reseller) | Saved expansion state removed; Representative level set inactive | Unintended |
| Account Value Tiers (Reseller) | Column-header `autoSizeColumnWidth` false → true (overrides fixed widths) | Unintended |
| Channel Trend KPI slicer and trend (Channel) | Saved selection Net Sales → Gross Margin % (left from testing) | Unintended |
| Customer Concentration (Customer) | Axis label "Share of observed value" → "Net Sales %"; sort by Net Sales Value Decile ascending → share measure descending | Unintended |
| Monthly Active Consumers; Customer Mix (Customer) | Month Year ascending sort removed | Unintended |
| Recency by Frequency (Customer) | Field-parameter `nativeQueryRef` only; displayed label unchanged | Harmless |
| `pages.json` | Opening page Executive Overview → Reseller & Sales Force Analytics | Unintended |
| Four Customer Analytics visuals | Schema 2.9.0 → 2.15.0 and JSON key order | Serialization |

Bookmarks (including Reset Filters), `report.json`, every `page.json` (visual interactions), the theme and the tooltip pages were unchanged. Desktop also rewrote the logo SVG with identical content.

**Restoration (approved).** The 9 PBIR files were restored to `6c93d73` with `git restore` on their explicit paths. `diagramLayout.json`, the untracked Archive file and the local caches were preserved (hashes unchanged).

| Check | Result |
|---|---|
| Report and model definitions against `6c93d73` | All 372 tracked `powerbi/` files match on Git's normalized hash; 371 are byte-identical to a fresh checkout. The logo SVG matches the committed blob byte for byte but has LF line endings, where a Windows checkout writes CRLF |
| Restored defaults | Executive Overview opening page; Scorecard expansion state; Account Value Tiers fixed widths; Channel Trend KPI default Net Sales; Customer Concentration decile sort; Month Year sort on Monthly Active Consumers and Customer Mix: all present |
| `check_model_metadata.ps1` | **PASS:** 193 columns, 97 MDX disabled, 91 dependencies |
| Inventory | 32 tables (18 visible, 14 hidden); 181 measures (85 visible, 96 hidden); 193 columns; 14 relationships; 5 hierarchies; 23 calculation items |
| Report references | 184 unique, 0 unresolved |
| PBIR validation (`powerbi-report-author validate`) | 0 errors; 3 warnings (online schemas unreachable) |
| Model View | 1 layout, 32 of 32 nodes retained |

**Lesson, now a CLAUDE.md rule:** never save Desktop during viewing, validation, slicer testing or screenshot capture; take a pre-save baseline before an intentional save, compare afterwards, and restore unintended changes by explicit path before committing.

**Step 32.4 complete.** The Model View screenshot is deferred to the next controlled Desktop viewing session.

### 9.37 Report filter governance (Step 32.5, 2026-12-13, offline)

**Audit (read-only).** The 75 filters were inventoried and classified ([architecture.md](architecture.md) §11.4). All are hidden in reading view, and none duplicates a slicer. The five Reset Filters bookmarks capture the report filter and the visual filters on their target visuals, but not the hidden or locked flags or the pane state.

**Change (approved).** In `report.json`, `objects.outspacePane[0].properties.visible = false` was added and `expanded = false` was kept. The property was confirmed in the installed Desktop build 2.160.1233.0, whose report-level `outspacePane` object defines `expanded` and `visible` booleans; the CLI validator does not check this object. Desktop stayed closed, with no refresh and no model change.

| Check | Result |
|---|---|
| Tracked changes against `ea888c4` | `report.json` only (+7 lines, CRLF line endings kept); the semantic diff is one property: `outspacePane[0].properties.visible = false` |
| Filters | 75 before and after: 74 page and visual filters identical (field, condition, hidden, locked), and the report filter is still hidden and locked |
| Slicers, bookmarks, interactions, pages | Unchanged: no other report file differs from `ea888c4` |
| Restored defaults (§9.36) | Intact: the restored files are unchanged, and the opening page is still Executive Overview |
| Semantic model and `diagramLayout.json` | Unchanged (41 tracked model files) |
| PBIR validation (`powerbi-report-author validate`) | 0 errors; 3 warnings (online schemas unreachable) |
| `check_model_metadata.ps1` | **PASS:** 193 columns, 97 MDX disabled, 91 dependencies |
| Report references | 184 unique, 0 unresolved |

**Pending.**
- **Manual Desktop check (32.6):** the report opens, the Filters pane is hidden in reading view, analytical behavior is unchanged, and the Model View screenshot is captured. Do not save Desktop.
- **Step 36:** confirm in Service reading view that the pane is hidden.

**Step 32.5 implemented and offline validated.**

### 9.38 Step 32 regression validation and completion (Step 32.6, 2026-12-13)

**Manual Desktop validation (user, 7 of 7 passed).** The checks covered three things: that the report opens, that the Filters pane is hidden in reading view, and that analytical behavior is unchanged. The Model View screenshot `assets/screenshots/enterprise-model.png` (2031 × 1165) was captured and accepted. Desktop was closed without saving.

**Final integrity checks (offline, against `ea888c4`).**

| Check | Result |
|---|---|
| Report definitions | Only `report.json` differs, by one property: the approved `outspacePane` `visible = false` |
| Semantic model and `diagramLayout.json` | Unchanged |
| Inventory | 32 tables (18 visible, 14 hidden); 181 measures (85 visible, 96 hidden); 193 columns; 14 relationships; 5 hierarchies; 23 calculation items |
| Filters | 75 kept: 74 page and visual filters identical to the 32.5 baseline, and the report filter still hidden and locked |
| Report references | 184 unique, 0 unresolved |
| `check_model_metadata.ps1` | **PASS:** 193 columns, 97 MDX disabled, 91 dependencies |
| PBIR validation | 0 errors; 3 warnings (online schemas unreachable) |

Historical reconciliation suites were not repeated, because no measure, DAX, relationship or data changed in Step 32.

**Carried forward.**
- **Step 36 publication validation:** confirm in Service reading view that the Filters pane is hidden for consumers.
- **Step 37:** the optional observations deferred from Step 32.1 (§9.34, §10).

**Step 32 complete.**

### 9.39 About page and portfolio authorship (Step 33, 2026-12-13)

**Scope (PBIR and documentation only; no SQL, DAX, TMDL, `diagramLayout.json`, theme, filter or bookmark change).** New hidden About page (`ab0f7e2c4d6a8b1c3e5f`: page settings and 46 native shapes, text boxes and header copies); one information button on each analytical page; navigator width and page-visibility settings on all six navigators. Design and content: [specs/about.md](specs/about.md); decision: [architecture.md](architecture.md) §11.5.

**Navigation troubleshooting.** Each Desktop check was closed without saving.

| Attempt | Change | Desktop result |
|---|---|---|
| 1 | About as a sixth visible page; navigator unchanged (1304 px, padding 4, 10 pt) | All other About checks passed. Navigators wrapped into a second row with a vertical scrollbar on all six pages |
| 2 | Pre-approved fallback: padding 2, font 9 pt | Scrollbar persisted. Reverted |
| 3 | Revised design: About hidden (`HiddenInViewMode`), information buttons on the five analytical pages, navigator 1264 px, padding 4, 10 pt | Buttons correct. About still listed in the navigator; scrollbar remained |
| 4 | `pages.showHiddenPages = false` and `pages.showTooltipPages = false` on all six navigators | **Passed:** five tabs in one row, no scrollbar or truncation |

**Root cause of attempt 3.** Page visibility and navigator inclusion are separate settings. With the navigator's `pages` properties unset, Desktop listed the hidden page. The property names were verified in the visual capability schema bundled with the authoring CLI (`pageNavigator` object `pages`: `showHiddenPages`, `showTooltipPages`, `showByDefault`, `showPage`). `showByDefault` and the per-page `showPage` were not needed and are not set.

**Offline checks.** `powerbi-report-author validate` after every batch: 0 errors, 3 warnings (online schemas unreachable). Before each edit, a hash baseline confirmed that the preceding Desktop session had written nothing.

**Manual acceptance (report owner, 2026-12-13): passed.**
- About page: layout, text fits without scrolling, architecture diagram, typography and branding; reserved link area empty.
- Navigation on all six pages: five tabs in one row with full labels and no scrollbar.
- Information buttons open About; About's navigator returns to each analytical page.
- Executive Overview opens first.

**Final integrity checks (against `7610477`).**

| Check | Result |
|---|---|
| Changed tracked files | `pages.json` (+1 line: About after Reseller & Sales Force) and the five analytical navigators (width 1304 → 1264; `pages` object added) |
| New files | About page (`page.json` and 46 visuals), five information buttons, `docs/specs/about.md`, `assets/screenshots/about.png` |
| Semantic model, `diagramLayout.json`, SQL, DAX | Unchanged |
| `report.json` (Filters pane hidden), bookmarks, theme, registered resources | Unchanged |
| Existing analytical visuals | Unchanged apart from the navigators |
| Opening page | Executive Overview (`activePageName` unchanged) |

Historical reconciliation suites were not rerun: no measure, DAX, relationship or data changed. The best-practice scan (§10) was not rerun; the About page adds only object types already covered by the accepted report exceptions.

**About screenshot (`assets/screenshots/about.png`).** Captured manually from the Desktop canvas by the report owner, following the §9.33 process. It reflects the final design: five tabs with none selected, no information button, nothing selected, and no tooltips or scrollbars; all text is readable.

**Approved exception (2026-12-13):** the image is **2156 × 1267** (8-bit RGB), not 2328 × 1368 like the analytical set. Its aspect ratio (1.7017) matches the canvas (1.7021). It was not resized or recaptured. Step 34 sets consistent dimensions across all six screenshots, without upscaling.

**Accidental Desktop save during capture (2026-12-13).** Desktop was saved by mistake during the screenshot session. Investigation against the hash baseline taken before Desktop was opened:
- All **424 of 424** report and model files matched exactly; none was added or deleted.
- The tracked `.pbi/editorSettings.json` showed no difference from `HEAD`.
- The save changed only file timestamps and Desktop's git-ignored local settings. The data cache was not refreshed.

No recovery was necessary.

**Carried forward.**
- Step 34: replace the five analytical screenshots, which predate the Step 33 header change, and establish consistent dimensions for all six screenshots, without upscaling.
- Step 35: add the verified GitHub and LinkedIn links to the About page's reserved area before public release.
- Step 36: in the Power BI Service, verify that the information buttons open the hidden About page and that the Filters pane is hidden in reading view.

**Step 33 complete.**

### 9.40 Portfolio screenshot acceptance (Step 34.4, 2026-12-14)

**Scope (screenshots and documentation only; no report, semantic model, SQL or DAX change).** The six report screenshots in `assets/screenshots/` were replaced. The report owner captured them manually from the Desktop canvas and closed Desktop without saving.

**Processing.** Each raw capture is 2328 × 1368. The same crop (x 1, y 1, 2326 × 1366) removed the one-pixel Desktop surround from all four sides. Nothing was resized, resampled or distorted, and every pixel of each final image equals the corresponding raw pixel (0 differences in all six).

| File | Final size | Result |
|---|---|---|
| `executive-overview.png` | 2326 × 1366 | Accepted |
| `product-performance.png` | 2326 × 1366 | Accepted |
| `channel-territory-performance.png` | 2326 × 1366 | Accepted |
| `customer-analytics.png` | 2326 × 1366 | Accepted (recaptured successfully) |
| `reseller-sales-force-analytics.png` | 2326 × 1366 | Accepted |
| `about.png` | 2326 × 1366 | Accepted |

**Acceptance checks.**
- **Default states:** Month Ending *Latest*, YTD, Fiscal, reporting cutoff November 30, 2013, and each page's default selectors (Customer Analytics: Territory *All*, *Customers*, *Net Sales %*).
- **Navigation:** the final design. Each analytical page shows its own tab selected and the information button; About shows no selected tab and no button.
- **Clean capture:** no tooltips, hover icons or selected visuals.
- **Enterprise Model View:** `enterprise-model.png` is unchanged, byte for byte.

**Approved exception (2026-12-14):** the thin navy outline around the header is kept. This set supersedes the §9.39 size exception for `about.png`.

**Observed report behavior, not a capture fault:** *Net Sales by Region* and *Top Product Sales Gains and Declines* scroll in their default state. Both are deferred to Step 37 ([architecture.md](architecture.md) §13).

**Integrity.** Compared with SHA-256 baselines taken before the capture session: PBIR, TMDL, PBIP, the tracked `.pbi` settings, `diagramLayout.json`, the local data cache and the documentation were unchanged by the captures. The only differences were the six screenshots and two git-ignored `localSettings.json` files that Desktop writes. No file was added or removed under `powerbi/` or `assets/`. Model inventory recounted from TMDL: 32 tables, 181 measures, 193 columns, 14 relationships, 5 hierarchies, 23 calculation items.

Historical reconciliation suites were not rerun: no measure, DAX, relationship or data changed.

**Step 34 complete.**

### 9.41 Publication readiness and security audit (Step 35.1, 2026-12-14, read-only)

**Scope.** Tracked files and Git history (all file versions and commit messages), screenshots, Power BI project artifacts, documentation and licensing. No file, Git reference or repository setting was changed.

**Results.**
- No credentials, keys, tokens or other secrets were found. The check was pattern and entropy based, without a dedicated secret scanner, so it is not exhaustive.
- A Windows username in one validation output and a local machine name in three were identified as unnecessary personal or environment information.
- Open before release: no license, the README overstated deployment safety, and the About page and README had no portfolio links.
- Commit identities use a GitHub no-reply address. No sample database, backup or data file is in the repository.
- Recommendation accepted: publish the existing Git history without rewriting it.

### 9.42 Repository cleanup and licensing (Step 35.2, 2026-12-14)

**Scope (no report, semantic model, SQL or DAX change).**

| Item | Change |
|---|---|
| Privacy redaction | The absolute model path in `28_2_model_metadata_check_2026-12-11.txt` is now repository-relative. The machine name in the three `71_refusal_test*_2026-12-09.txt` files is now `<server>` |
| Metadata check script | `check_model_metadata.ps1` logs the model folder relative to the repository (folder name only if outside). Check logic unchanged |
| License | Root `LICENSE` (MIT) for original project work; README states the third-party exclusions |
| Documentation | README deployment statement corrected; `CLAUDE.md` wording updated and linked from the README |
| Hygiene | `powerbi/Archive/` added to `.gitignore`; local contents kept |

**The four redacted files are privacy-only redactions, not regenerated validation results.** Only the identifier text on one line of each file was changed; recorded results, dates and messages are otherwise unchanged, and no test was rerun.

**Verification.**
- All tracked files under `powerbi/` are byte-for-byte unchanged (SHA-256 before and after).
- The metadata check returns the same counts and PASS result as before the change.
- A targeted rescan of tracked files found no local username, machine name, user-profile path or secret pattern. Relative documentation links resolve.

**Residual risks and open items.**
- **History:** the redacted identifiers remain accessible in historical commits. History is preserved by decision; no commit was rewritten.
- **Step 35.4:** the redistribution terms of the Microsoft-provided Power BI base theme (`Fluent2-CY26SU10.json`) are unverified. The theme is unchanged.
- **Step 35.4:** Microsoft's sample repository states that its samples and templates are MIT-licensed but does not name the sample databases in that statement.

### 9.43 Professional identity and portfolio links (Step 35.3, 2026-12-14)

**Scope.** Two native Web URL buttons on the hidden About page (*GitHub Repository*, *LinkedIn Profile*), the same two links in the README, and a new `about.png` ([specs/about.md](specs/about.md)). No semantic model, analytical page, tooltip page, SQL, DAX or `diagramLayout.json` change. No refresh, publish or save.

**Offline checks.** `powerbi-report-author validate`: 0 errors and 3 schema-unreachable warnings, the same counts as before the change. Both actions hold the exact addresses; the page remains hidden.

**Manual validation (report owner): all 16 checks passed.** Both destinations open correctly, report navigation works, and the appearance, alignment, spacing and branding are accepted. The owner also had an About page screenshot reviewed with ChatGPT and accepted. Automated requests could not verify the addresses (GitHub returns 404 while the repository is private; LinkedIn blocks automated clients), so the manual check is the verification of record.

**Screenshot.** `about.png` is 2326 × 1366, a native render with nothing resized or resampled.
- **Method (differs from §9.40):** `powerbi-report-author preview --screenshot` at scale 1, with the Desktop window temporarily widened so the canvas rendered at exactly 2326 × 1366. That rectangle was extracted losslessly from the 2392 × 1600 window capture, and the window was restored.
- **Review:** canvas only, with both links; no Desktop chrome, cursor, tooltip or selection outline; aligned with the previous image at zero pixel offset. Text anti-aliasing differs slightly from the manual captures.

**Integrity.** 626 files were hashed before Desktop opened. After Desktop closed without saving (no unsaved changes, no save prompt), only `about.png` differed, including both button definitions and the git-ignored local files. Historical reconciliation suites were not rerun.

**Step 35.3 complete. Step 35.4 is next.** The open items in §9.42 and the technical debt in §9.40 and [architecture.md](architecture.md) §13 are unchanged.

### 9.44 Final publication readiness check (Step 35.4, 2026-12-14)

**Scope.** Read-only checks of the repository, its history and a fresh clone at commit `e92416b`, then documentation updates only. Power BI Desktop stayed closed. No database, refresh or reconciliation suite was run.

| Area | Result |
|---|---|
| Security and privacy | Pattern scan of every object in Git history (1,199 file versions, 48 commits): no credential, token, key or secret pattern found. No data cache, database backup or secret-like filename was ever committed. Commit identities are GitHub no-reply addresses. Current files hold none of the redacted identifiers |
| Accepted exposure | The redacted username and machine name remain in historical file versions (§9.42) |
| Scanner | This step used custom patterns only. A dedicated scanner, Gitleaks, was run afterwards, before the release (§9.45) |
| Remote | Only `main`: no other branch, tag or pull request reference, and no Wiki content. Signed-out requests return 404, consistent with a private repository |
| Clean clone | A fresh clone with long-path support disabled matched the tracked file list (622 files) with no cache, local settings or archive file. 293 relative links resolve case-sensitively; PBIP, report and model references, the deployment script includes and the runbook paths resolve; JSON files parse |
| Rendering | Static checks only: tables and Mermaid source read. Two rows of the validation-runner table in §4 omit the last cell, which renders blank. Rendering on github.com is a manual check |

**Licensing.**

| Item | Verified | Not verified |
|---|---|---|
| Original work | Root `LICENSE` (MIT); README states exclusions, AI-assisted development and Microsoft non-affiliation | |
| AdventureWorks sample data | [sql-server-samples license](https://github.com/microsoft/sql-server-samples/blob/master/license.txt) is MIT, Copyright (c) Microsoft Corporation; [Microsoft Learn](https://learn.microsoft.com/en-us/sql/samples/sql-samples-where-are/) says the samples are MIT-licensed. No database file is committed | The [release page](https://github.com/microsoft/sql-server-samples/releases/tag/adventureworks) for the backup files states no license |
| Power BI base theme | Microsoft commits base theme files of this kind in its own MIT-licensed public repositories, for example [fabric-cicd](https://github.com/microsoft/fabric-cicd) (`CY24SU10.json`) and [fabric-samples](https://github.com/microsoft/fabric-samples) (`CY25SU12.json`) | No license grant was found that names `Fluent2-CY26SU10.json`, and no Desktop license clause on redistributing it was located |

The base theme point is judged a residual risk, not a publication blocker. The file is unchanged.

**GitHub settings.** Issues, Projects, Actions logs, secret scanning, push protection, description and topics could not be inspected from this environment and are manual checks before release. No workflow file exists in any commit. No setting or visibility was changed.

**Reproduction.** The clone check covers portability of the files only. The deployment and refresh have not been reproduced on a clean machine (accepted limitation).

**Integrity.** All tracked files under `powerbi/` are byte-for-byte unchanged (SHA-256 before and after). Relative documentation links resolve. Historical reconciliation suites were not rerun.

**Step 35.4 complete. Public release (Step 35.5) requires explicit approval.** The technical debt in §9.40 and [architecture.md](architecture.md) §13 is unchanged.

### 9.45 Public GitHub release (Step 35.5, 2026-12-14)

**Scope.** The report owner changed the repository to public. Documentation is the only project change; no report, semantic model, SQL or DAX file changed, Power BI Desktop stayed closed and nothing was published to the Power BI Service.

**Dedicated secret scan (before release, at commit `abebbdc`).** Gitleaks 8.30.1, a portable copy from the [official release](https://github.com/gitleaks/gitleaks/releases/tag/v8.30.1) with a verified SHA-256, run locally with default rules and full redaction. A planted fake token was detected first, confirming that the scanner reports findings.

| Target | Coverage | Findings |
|---|---|---|
| Git history | All 49 commits on all references | 0 |
| Tracked files | Exported copy of all 622 files; 10 image files skipped by the default allowlist | 0 |
| Commit messages and author fields | All commits | 0 |
| SVG files (skipped by default) | Both distinct versions in history, scanned as text | 0 |

**Scan limitations.** Detection relies on known patterns and entropy, so an unusual or plain-word password could be missed. PNG images cannot be scanned as text. GitHub-side content (issues, Actions logs) and local objects not reachable from a branch or tag were not covered. The scan read only local files, but network access was not blocked at the operating system level. Privacy identifiers are outside its rules (§9.42). Later commits, including this documentation update, were not scanned with Gitleaks.

**Release checks.**

| Check | Result | Source |
|---|---|---|
| Pre-publication manual GitHub checks | 15 of 15 passed | Report owner |
| Signed-out public access checks | 8 of 8 passed | Report owner |
| Secret Protection and push protection | Enabled | Report owner |
| Secret scanning alerts | Zero so far; **full history scan still in progress** | Report owner |
| Visibility, license detection, website and topics | Public, MIT, LinkedIn address, 12 topics | Signed-out GitHub API |

**Outstanding security follow-up.** GitHub's full history secret scan had not finished, so it is not a completed check. Confirm that it finishes and review any alerts.

**Accepted residual risks (report owner).** Redacted identifiers remain in historical commits (§9.42); no license grant was found that names the Power BI base theme file, and the AdventureWorks release page states no license (§9.44); deployment has not been reproduced on a clean machine.

**Step 35.5 complete, with the follow-up above. Next milestone: Step 36, Power BI Service Publication**, which requires explicit approval. The technical debt in §9.40 and [architecture.md](architecture.md) §13 is unchanged.

### 9.46 Native KPI card prototype (Step 36.3.3, 2026-12-14)

**Scope.** Two KPI compositions replaced by native cards with reference labels: Executive Overview **Net Sales** and Reseller **Quota Attainment %**. Six hidden card measures added (`KPI Comparison\Quota Attainment`, [metrics.md](metrics.md) §10.2); no other model object, calculation group, scorecard, chart or SQL object changed. Desktop evidence only: **the Power BI Service result is still open and decides acceptance**.

**Composition.** Net Sales: 3 visuals to 1 (rectangle, card, comparison matrix). Quota: 4 to 2 (card, status line). Interaction entries for removed visuals deleted (382 to 344, 420 to 380); the removed matrices had the same interaction settings as their cards.

**Card queries** (captured from Desktop, then run cold with the 1,362,944 KB query limit that reproduces the Service error):

| Card | Duration | Peak memory |
|---|---|---|
| Net Sales, six reporting periods | 0.65 to 0.83 s | 66 to 72 MB |
| Quota Attainment %, six reporting periods | 0.55 to 0.68 s | 54 to 62 MB |

The replaced quota matrix failed this limit at 1,331 MB.

**Quota regression** (`dax/validation/run_quota_card_checks.ps1`: card against base measures, and against `sql/validation/112_reseller_model_oracle.sql` on the original warehouse tables):

| Run | Result |
|---|---|
| Smoke, first case | 155 checks, 0 mismatches |
| Full run, 8 period cases (all, sales group; representative for 2) | All 36 queries completed with 0 mismatches. The run then stopped on a guard query (below), before printing its total |
| Guard contexts and default values (`-GuardsOnly`) | 20 checks, 0 mismatches |

Sales group "Not applicable" has no oracle key and was checked against the base measures only. Defaults: 95.0%, PY 98.3%, -3.4 pp, "Complete quarter: Q3 2013".

**Unexplained stall.** The base-measure variance query under a Sales Territory filter timed out once after 158 s (the query before it took 45 s against about 5 s elsewhere). With the engine idle it did not recur: each part and the combined query ran in under 0.6 s cold. No cause was established; it concerns the base measures, not the card measures.

**Net Sales labels.** Compared with the calculation items the old matrix used, over 300 period × territory × category contexts (127 with a blank side): 0 mismatches for CY, PY, Variance, Variance % and color.

**Differences from the old composition.** When PY is blank the card keeps the "PY" heading (the matrix hid the column). The report-page tooltip now covers the whole card, including the comparison values. Reference values line up with the other cards to within about 1 px; the reference headings sit about 4 px lower, a tighter heading-to-value gap than the matrix had.

**Not done.** No model refresh (measure-only change), no Desktop save, no republication. README and architecture object counts are unchanged until the prototype is accepted.

### 9.47 Consolidated Service remediation (Step 36.3.4, 2026-12-14)

**Prototype acceptance.** The user republished the Step 36.3.3 prototype privately and reported all 18 Power BI Service acceptance checks passed, including native reference labels, no column resizing or cell selection, tooltips, Reset Filters, Quota Attainment without resource errors and all six reporting periods.

**Scope.** 28 remaining KPI compositions converted to native cards (30 in total, [report-design-standards.md](report-design-standards.md) §6); explicit interactions for eight local selectors; report-page tooltips for Net Sales by Channel and by Product Category; action tooltips on five Reset Filters buttons; a larger Account Value Tiers tooltip with the tier rule; Reseller Reporting Period limited to MTD, QTD, YTD and R12M and removed from the sync group. No SQL, quota methodology, page name or model object removal. **Desktop evidence only; the Power BI Service result is open and decides acceptance.**

**Defect found and fixed.** A card reference label converts number-like text back to a number: `+127` showed as `127.00` and `-3` as `-3.00`. Numeric variance labels are now bound to numeric measures (`Var` item, signed format). The accepted Net Sales prototype had the same latent defect for variances under 1,000 in magnitude, so the four Net Sales cards now use `Net Sales Card Variance`.

**Equivalence with the replaced compositions** (`dax/validation/run_kpi_card_checks.ps1`): for 18 metrics, value, PY, displayed variance, variance %, variance color, variance = CY − PY and the CY and PY format strings. Three scopes: seven month ends × Fiscal and Calendar × six periods; sales territory × channel; product category × channel.

| Run | Result |
|---|---|
| Full run | 55 queries, 22,204 checks, **1 mismatch**: `Gross Margin % CY` was formatted `0.0%`, the base measure `#,0.0%` (visible only from ±1,000%) |
| After the format fix, Gross Margin % only | 818 checks, 0 mismatches |

A blank variance or variance % is compared as the `N/A` the card shows for blank. Coverage includes positive, negative, zero and N/A variances, except that Returning Customers, Returning Customer Share % and Orders per Active Customer had no negative case in these scopes. The old Returning Customer Share % table also listed a Variance % column; it returned blank in all 204 contexts, so the card omits it.

**Quota card regression** (`run_quota_card_checks.ps1`): 45 queries, 514 checks, 0 mismatches, slowest 5.0 s. 16 oracle keys do not exist (sales group "Not applicable") and are **untested** against SQL; those cases were compared with the base measures. The stall recorded in §9.46 did not recur.

**Card query performance.** The 22 distinct queries Desktop sent for the 30 cards, run cold with the 1,362,944 KB limit for YTD, R12M and Daily (no Daily on the Reseller page): 64 runs, 0 errors, **84 to 778 ms, 10 to 93 MB** peak. The maximum memory is the Gross Margin % card. Targets (under 3 s, under 500 MB) met locally.

**Report checks** (static, plus Desktop screenshots of all pages): 0 integrity problems; 30 native cards, 47 tooltip links, 612 field references; each selector filters one visual and none of the other data visuals; Reseller slicer unsynchronized with four periods and default YTD, the other four synchronized with six; five Reset Filters buttons keep their bookmarks and have the tooltip; no bookmark references a removed visual. `check_model_metadata.ps1` passes. The report validator reports 0 errors and 3 warnings for schemas it could not fetch.

**Value tier tooltip.** The first 420 × 300 layout scrolled and clipped its longest text. At 420 × 330 the longest tier description (tier B, checked with a temporary filter that was then removed) fits without a scrollbar.

**Not tested** (needs a person in the Service): hover behavior of the two new bar tooltips and the tier tooltip in place; clicking Reset Filters; slicer selection effects and cross-page period synchronization; the pane, navigation and appearance checks of earlier steps.

**Object counts.** Measures 181 → 237 (6 quota card, 50 in this step); tables 32, columns 193, relationships 14, hierarchies 5, calculation items 23 unchanged. Report visuals 332 → 274; pages 39 → 40 (34 tooltip pages).

**Not done.** No model refresh, no Desktop save, no republication, no commit. Portfolio screenshots still show the old cards and are recaptured after Service acceptance. Step 36 is not complete; the Step 35 follow-ups (GitHub secret scan confirmation, §9.45; base theme redistribution terms, §9.42) remain open.

### 9.48 Service validation corrections (Step 36.3.5, 2026-12-14)

**Service acceptance of Step 36.3.4** (user, private republication): **29 of 35 checks passed**; the native KPI cards remain accepted. Failed: Account Value Tiers tier name and metrics; its longest description without scrolling; Reseller offers four periods; Daily and WTD elsewhere do not affect Reseller; Reseller selections do not affect other pages; the combined quarterly chart and scorecard check (missing hierarchy icons). Also reported: scrollbars on three Customer card tooltips and alignment on two Reseller tooltips.

| Finding | Root cause | Status of the cause | Correction |
|---|---|---|---|
| Tooltip scrollbars | Note text longer than its table; it also scrolled in Desktop. The same fault affected most KPI note pages | Confirmed | 30 tooltip pages resized (420 wide, height per longest text) |
| Active and New Accounts alignment | Message held by a numeric measure, right-aligned by default | Confirmed | Left alignment |
| Value Tier tooltip | The description table had almost no spare height. Why the tier name and metrics failed in the Service was not reproduced | Partly established | 480 × 434 layout; tier name in its own table (new hidden measure `Account Value Tier Name`) |
| Reseller periods (three checks) | The definition and the publishing Desktop session both showed four unsynchronized periods. State saved by the Service for the earlier synchronized slicer is the likeliest explanation | **Probable, not confirmed** | New visual ID `e5f1c8a2b9d34706a1c2`, new filter name; Reset bookmark updated and now stores the four-value filter. No interaction entry referenced the old ID |
| Missing hierarchy icons | The theme sets `visualHeader.show = false` for all visuals and none overrode it | Confirmed | Drill up, Drill down, Next level and Expand on the five hierarchy visuals; Executive Overview has none |

**Structural validation.** `check_model_metadata.ps1` passes. 0 integrity problems: 275 visuals, 47 tooltip links, 614 field references, 30 native cards, unchanged selector interactions. The report validator reports 0 errors and 3 warnings for schemas it could not fetch (bookmarks are among them).

**Interactive validation** (Desktop, on a scratch copy of the project; the real project was not opened and its data cache is unchanged):

- Each tooltip note was replaced, in the copy only, with its longest text: all note tooltips show in full without scrollbars; Value Tier checked for tier A. The quota note under an unsupported filter was sized by line count, not rendered. The Region Sales and Quota Quarter pages scroll when viewed without a hover filter (all rows listed).
- Reseller offers MTD, QTD, YTD, R12M. R12M and MTD chosen there left the other four pages unchanged; Daily and WTD chosen elsewhere left Reseller unchanged; the four pages stayed synchronized.
- Reset Filters on Reseller returned R12M to YTD (button, Ctrl+click) and MTD to YTD (bookmark pane), keeping four options.
- All five hierarchy visuals show the four icons; next level worked on each, plus drill up and expand on the scorecard. Desktop's editing view also shows filter, focus and menu icons regardless of the setting; their hiding applies in reading view only.

**Quarterly chart and scorecard.** Neither definition nor the logic of their measures had changed in Step 36.3.4. Against SQL on `FactResellerSales` and `FactSalesQuota` for Nov 30, 2013: 8 quarters (quota, eligible sales, attainment; none for the quarter in progress) and 17 representatives for fiscal YTD (net sales, quota, attainment, variance): 92 checks, 0 mismatches. A territory filter blanks quota and attainment. No calculation or chart change.

**Defect found on opening, fixed.** The user's first open of the project failed: the bookmark filter added for the Reseller slicer carried `isHiddenInViewMode` and `isLockedInViewMode`, which the bookmark schema does not allow (they belong only in the visual's own filter, where they remain). The report validator had skipped that schema, so its 0 errors did not cover the file. Both properties were removed. On Desktop 2.160.1233.0, a scratch copy with them reproduced the error and loaded no report; a copy of the fixed project opened without it, and Reset Filters returned R12M to YTD with four periods. The earlier interactive session had rendered a copy that contained them; why is not established.

**Observed, not changed in this step.** Reset Filters on Reseller leaves the scorecard collapsed to sales groups, while the page opens with groups expanded; the bookmark's scorecard entry is as committed. Step 36.3.6 (§9.49) makes the collapsed state the default.

**Object counts.** Measures 237 → 238; report visuals 274 → 275; tables, columns, relationships, hierarchies, calculation items and pages unchanged.

**State at the end of the step.** Service validation of all six failed checks and the tooltip findings was pending. No refresh, Desktop save, republication or commit was done by the step.

**Service acceptance of Step 36.3.5** (user, private republication): **22 passed, 0 failed, 0 not tested**. All previously reported Service defects are resolved.

### 9.49 Hierarchy default levels (Step 36.3.6, 2026-12-14)

**Standard.** Every visual with a drillable hierarchy opens at its top level, and Reset Filters returns it there ([report-design-standards.md](report-design-standards.md) §2).

| Page | Visual | Hierarchy | Default level | Visual definition |
|---|---|---|---|---|
| Product Performance | Product matrix | Category › Subcategory › Product | Category | Already at top |
| Product Performance | Gains and declines bar | Subcategory › Product | Subcategory | Already at top |
| Channel & Territory Performance | Sales Territory matrix | Group › Country › Region | Group | Already at top |
| Customer Analytics | Customer Territory matrix | Group › Country › Region | Group | Already at top |
| Reseller & Sales Force Analytics | Sales Representative Scorecard | Sales Group › Representative | Sales Group (three groups) | Representative set inactive; saved expansion removed (expanded since Step 29.4) |

Executive Overview has no hierarchy visual, and no tooltip or About page has one. The four page Reset bookmarks now store `activeProjections` with the top-level field for the five visuals. No SQL, DAX, TMDL, sorting, formatting, interaction or slicer state changed: five files (one visual, four bookmarks).

**Schema and structure.** The five bookmarks validate against the published bookmark schema 2.1.0 (the declared 2.2.0 is not published); the same check rejects the Step 36.3.5 defect. `powerbi-report-author validate`: 0 errors, 3 schema-unreachable warnings. 0 integrity problems (275 visuals, 617 field references).

**Interactive validation** (Desktop, on a scratch copy whose edited files are byte-identical to the project's). On each of the five visuals, Expand all and Next level, then Reset Filters, returned the top level; so did expanding one row on the four matrices and drilling into one bar on the bar chart. Sort order and the four header icons remained.

**Actual project** (`Executive Overview.pbip`, Desktop 2.160.1233.0). Opened without report definition errors; all five analytical pages showed the top level and default slicers; no unsaved changes; closed without a save prompt. No file changed by opening it, and the data cache is unchanged.

**Pending Service validation.** Hierarchy defaults and Reset Filters on the five visuals. Choose **Reset to default** first, or the Service may show a previously saved drill state.

**Service acceptance of Step 36.3.6** (user, private republication): **6 passed, 0 failed, 0 untested.** The user then saved and republished from Desktop; the baseline comparison of that save is in §9.50.

### 9.50 Final analytical and visual refinements (Step 36.3.7, 2026-12-15)

**Baseline after the user's Desktop save.** Desktop was closed (0 processes). All 375 files under `powerbi/` were compared with the end-of-36.3.6 hashes: 9 changed, 0 added, 0 removed. The data cache hash was unchanged. The user's intentional changes were preserved; nothing was restored.

| Changed file | Change | Disposition |
|---|---|---|
| Both `.pbi/localSettings.json` (model, report) | Machine binding signature only (gitignored) | Ignored |
| `%2AMeasures.tmdl` | One blank line | Serialization only |
| Value Tier tooltip, five tables | Schema 2.9.0 → 2.15.0; `autoSizeColumnWidth` false → true | **Intentional (user); kept**, now `growToFit` (below) |
| Account Value Tiers (Reseller) | `autoSizeColumnWidth` false → true, custom widths left in place | Kept, now `growToFit`, widths removed (below) |

**Scope.** One coordinated package approved by the step prompt. No SQL object, source table, relationship, quota rule, KPI card, hierarchy default or `diagramLayout.json` changed. No refresh, republication, commit or push.

**Changes.**

| Request | Change |
|---|---|
| B. Variance labels | Executive Overview *Net Sales by Channel* and *Net Sales by Product Category* now put the existing hidden measure `Net Sales CY Variance Label` on the current-year bar: its value (bar length) is Net Sales CY and its dynamic format string prints Net Sales Variance % (N/A, N/M preserved). Label position Outside end, prior-year label off, sorted by the label measure descending, colors, sorting and the report-page tooltips unchanged. Inner padding 12% (channel), 10% (category); Channel & Territory *Net Sales by Channel* 12%, *Net Sales by Region* 5% (outer 0, fixed category width removed, container spacing tightened) |
| C. Subtitles | Business-question subtitles on 25 analytical visuals (inventory in [report-design-standards.md](report-design-standards.md) §15). Relocated methodology is in each visual's accessible description (alt text) and, where one already existed, its tooltip. Snapshot visuals use three new hidden measures that show the question, or the snapshot-context message when no snapshot exists |
| D. Product gains and declines | Container spacing (title, subtitle, plot area) 0, padding 2/2, inner padding 12%, outer 0: all ten bars (top 5 and bottom 5) show without a scrollbar; hierarchy navigation, sort, calculations and tooltips unchanged |
| E. Regional chart | Renamed *Regional Sales Gains and Declines*; plots every region by the new hidden measure `Territory Net Sales Change` (the top-N logic is not used; its measures stay in the model), sorted descending, green/red by `Territory Net Sales Change Color`, tooltips Net Sales CY and PY. **Finding:** the old chart showed 6 of 10 regions; Germany and Australia were excluded because `Net Sales Change` is blank when a channel in the region has sales in only one window. `Territory Net Sales Change` applies the same period-validity rule over the whole slicer selection instead of per region, so the ten regional changes add up to the KPI variance (+8,989,492) |
| F. Customer Purchase Frequency | Replaces *Customer Mix by First Purchase Year* at the same position (visual id kept). Method: [metrics.md](metrics.md) §9. New disconnected table `Param_PurchaseFrequency` and four measures. Customer Mix measures retained |
| G. Account Value Tiers tooltip | The four metric headers were wider than the table, which scrolled and clipped the last column. Headers shortened (*Net Sales T12M*, *Share T12M*, *Gross profit T12M*, *Margin % T12M*, *Declining accounts*), the definitions (declining, T12M, standard cost) moved into `Account Value Tier Notes`, all tables `growToFit`, custom widths removed and the page re-laid (heights 56, 52, 172, 54, 66; ends at 418 of 434). Accounts and Declining accounts counts are visible |
| H. Table sizing | [report-design-standards.md](report-design-standards.md) §7 *Table and matrix sizing*; Account Value Tiers set to `growToFit` (its six custom widths removed). All other analytical tables and matrices were already `growToFit` and no custom-width tooltip table was changed |

**Customer Purchase Frequency: actual distribution** (default filters: fiscal YTD, Jul 1 to Nov 30, 2013, Internet, all territories; 8,961 active consumers):

| Orders | Customers | Share | Net Sales | Net Sales per customer |
|---|---:|---:|---:|---:|
| 1 | 8,286 | 92.5% | 6,949,608.79 | 838.72 |
| 2 | 582 | 6.5% | 836,423.78 | 1,437.15 |
| 3 | 50 | 0.6% | 15,565.41 | 311.31 |
| 4 | 9 | 0.1% | 1,942.48 | 215.83 |
| 5 | 2 | 0.0% (0.02%) | 7,072.25 | 3,536.13 |
| 6+ | 32 | 0.4% | 13,837.82 | 432.43 |

The long-tail group starts at 6 because the profiled maximum is 19 orders (R12M: 38 customers with 6 or more, 0.2%) and a group starting at 10 would have held 14 customers.

**Independent SQL reconciliation** (original warehouse `FactInternetSales`, distinct `SalesOrderNumber` per `CustomerKey`, `OrderDate` inside the window; DAX through the live engine):

| Scenario | Result |
|---|---|
| Fiscal YTD, all territories | Customers 8,286 / 582 / 50 / 9 / 2 / 32 and the six Net Sales amounts equal SQL to the cent; sum 8,961 = Active Consumers CY |
| R12M | 13,481 / 2,031 / 300 / 68 / 20 / 38, sum 15,938 = Active Consumers CY; the six Net Sales amounts equal SQL (to the cent) |
| YTD, Australia | 1,732 / 215 / 16 and no customer in 4+ groups; sum 1,963 = Active Consumers CY; Net Sales equal SQL |
| MTD (November) | 1,995 / 35 / 4 / 0 / 2 / 0 equal SQL |
| Daily | 60, all in the first group |
| Empty context (no Consumer) | every group blank |
| Percentages | Sum to 100% in each case; an empty group while others have customers shows 0 customers and 0.0% |
| Order counting | Distinct orders (`Fact_Sales[Order Key]`), not lines: 8,961 customers and 9,943 distinct orders in the default window |

**Query performance** (live engine, no cache warm-up): the whole group table (six groups, four measures, default window) 74 ms; R12M 134 ms; Australia 91 ms; MTD/Daily/empty combined 225 ms. 26 storage-engine queries, about 20 MB peak. Well inside the 60 s watchdog.

**Desktop interaction checks** (scratch copy; the real project was not opened until the end): Reporting Period R12M changed the chart to 84.6% / 12.7% / 1.9% / 0.4% / 0.1% / 0.2% (SQL: 84.6%) and Reset Filters returned 92.5%; the territory matrix, Month Ending, Calendar and Reset behavior are unchanged (the chart is the same interaction target as before: NoFilter from selectors and cards, DataFilter from the territory matrix). All of Product, Channel & Territory, Customer, Reseller and Executive Overview were captured: no clipped labels, no scrollbar on the Product gains chart, regional chart, Value Tier tooltip, Account Value Tiers or the Executive territory matrix (its spacing was tightened because the new subtitle clipped the last row). *Net Sales by Region* still shows a scrollbar for its tenth region: ten regions with two bars each exceed the plot height of a 278 px row even at zero fixed category width. The baseline used a fixed category width of 16 px with the same constraint; the scrollbar was not compared with the baseline render.

**Findings.**

- A subtitle measure that *calls* another measure (`Customer Snapshot Context`) rendered as the visual title in Desktop although the DAX result was correct; self-contained measures render. The three new subtitle measures therefore repeat the snapshot-context logic.
- Opening a project whose model gained a calculated table shows the Desktop banner "One or more calculated tables need to be manually refreshed" (the table was not in the data cache). The chart still rendered: the query engine computed the tiny `DATATABLE`. **Choosing Refresh now was not done.** A full publish calculates the table in the Service. Do not accept the banner's Refresh on the real project without approval; it recalculates only calculated tables, never the SQL sources.
- The `assets/screenshots` portfolio images predate this step and are not refreshed.

**Structural validation.** `check_model_metadata.ps1` PASS (197 columns, 97 MDX disabled); `powerbi-report-author validate` 0 errors (3 schema-unreachable warnings); five bookmarks valid against schema 2.1.0; 0 integrity problems (275 visuals, 615 field references, 30 native cards, 47 tooltip links).

**Object counts.** Tables 32 → 33 (19 visible, 14 hidden); measures 238 → 247 (85 → 89 visible, 153 → 158 hidden); columns 193 → 197; relationships, hierarchies, calculation items, pages and visuals unchanged.

**State.** Service acceptance of this step is pending. Step 36 is not complete. Outstanding Step 35 follow-ups (GitHub secret-scan confirmation, §9.45; base-theme redistribution terms, §9.42) and Step 37 technical debt are unchanged.

### 9.51 Final formatting and Calendar filter correction (Step 36.3.8, 2026-12-15)

**Service acceptance of Step 36.3.7** (user, private republication): **23 passed, 0 failed, 0 untested.** The user also reported additional formatting observations (placement and size of Customer Purchase Frequency, number abbreviation in the Recency by Frequency matrix, Sales Channel textbox radius, bar thickness) and one functional defect: the Calendar slicer did not filter Customer Purchase Frequency in the Service.

**Safeguards.** Backup of `powerbi`, `docs`, `dax`, README before editing; Desktop closed before external edits (0 processes); no refresh, no SQL object change, no `diagramLayout.json` edit, no save; no commit, push or republication. The data cache file is unchanged.

**Calendar defect investigation.**

| Check | Result |
|---|---|
| Page `visualInteractions` | The Calendar slicer has no entry for the chart (default Filter); it has NoFilter only for the snapshot matrix and Customer Concentration (by design). Sync group `CalendarType` intact on all five pages |
| Calculation | `Purchase Frequency Customers` and `Net Sales` read `[CY Window Start]`/`[CY Window End]`, which switch on `[Selected Calendar Type]` for YTD |
| Desktop behaviour | Fiscal YTD 8,286 / 582 / 50 / 9 / 2 / 32 (8,961); Calendar YTD 13,595 / 1,841 / 274 / 67 / 21 / 36 (15,834); chart shows 92.5% -> 85.9% for 1 order. Calendar, Daily, R12M and Reset Filters verified in Desktop |
| SQL (original `FactInternetSales`, distinct `SalesOrderNumber` per customer, orders in the window) | Fiscal YTD 2013-11-30: 8,286 / 582 / 50 / 9 / 2 / 32 = 8,961; Calendar YTD 2013-11-30: 13,595 / 1,841 / 274 / 67 / 21 / 36 = 15,834; Fiscal YTD 2013-03-31: 4,666 / 366 / 15 / 10 / 5 / 5 = 5,067; Calendar YTD 2013-03-31: 3,374 / 117 / 13 / 10 / 4 / 5 = 3,523. DAX equals SQL in all four windows; group Net Sales equals SQL to the cent (5,831,217 and 2,678,946 at 2013-03-31) |
| Other periods | Daily, WTD, MTD, QTD and R12M give the same window for Fiscal and Calendar (verified at 2013-03-31 by DAX); no Calendar effect is expected there |

**Finding.** Neither a missing interaction nor a calculation that ignores Calendar Type was found: the chart follows the Calendar slicer in Desktop for every window in which Fiscal and Calendar differ (YTD). **The defect could not be reproduced locally, so no logic change was made.** One expected behaviour can look like a defect: outside YTD, Fiscal and Calendar are identical. To make the cause visible in the Service the chart tooltip now shows the "Reporting window" (dates and Calendar selection). **Service re-check requested:** with Reporting Period = YTD, toggle Calendar and hover the 1 order bar: Jul 1, 2013 to Nov 30, 2013 (Fiscal) with 8,286 customers versus Jan 1, 2013 to Nov 30, 2013 (Calendar) with 13,595. If the Service differs, send the Reporting Period, Month Ending and the tooltip text. The defect stays open until Service acceptance.

**Shared frequency groups.** The six-group set was kept (the 380 x 278 slot shows all six bars without scrolling, about 44 px per category); no reduction to five or four was necessary. The imported snapshot already holds `Orders To Date`, so no SQL change or refresh was needed. Default distribution (fiscal YTD, all territories): 8,286 / 582 / 50 / 9 / 2 / 32 of 8,961 (92.5% / 6.5% / 0.6% / 0.1% / 0.0% / 0.4%).

**Recency by Frequency reconciliation** (snapshot 2013-11-30, independent SQL on `FactInternetSales`: distinct orders to date per customer, recency by days since last order): all 16 populated Recency x group cells equal DAX for customers, Net Sales and Gross Profit (for example 0-90 days: 3,198 / 1,845 / 528 / 67 / 24 / 41 customers; Net Sales 1,719,521 / 4,918,755 / 2,388,187 / 203,206 / 139,790 / 94,663). Totals: 16,836 customers, 27,438,622 Net Sales, 11,279,092 Gross Profit; the group totals, recency totals and grand total agree, and 16,836 equals the previous 1, 2, 3+ total. The old 3+ column equals the sum of the 3, 4, 5 and 6+ groups (0-90 days: 660 = 528 + 67 + 24 + 41). Territory filter at another snapshot (Australia, 2012-06-30): 1,255 customers and 3,466,776 Net Sales equal SQL; groups without customers stay blank. All three selector options render in Desktop (Customers, Net Sales, Gross Profit) with full whole numbers, no scrollbar, the heatmap and legend; Reset Filters returns the Customers default.

**Performance.** Matrix grid with all four measures including the heatmap: 266 ms cold, 4.1 MB; with the heatmap over a selected metric 115 ms, 6.3 MB. Purchase Frequency measures with the new window measure: 146 ms, 36 MB peak.

**Visual validation (Desktop, scratch copy, then the actual project).** Positions swapped; six bars fit with no scrollbar; matrix columns match the chart groups; Sales Channel textbox radius 6; rendered bar thickness: Executive Net Sales by Product Category 21 px (reference), Executive Net Sales by Channel 21-22 px (was 41), Channel & Territory Net Sales by Channel 21 px (padding 59; 23 px at an intermediate 55; the original padding 12 was not measured). Interactions: the metric selector changes only the matrix; Calendar, Reporting Period and Reset Filters verified on the chart. A 100% label overlapped its bar in the narrower slot (Daily): value axis end raised from 1.1 to 1.22.

**Defects found and corrected during the step.** The first scratch open reported "Measure 'Lifecycle Net Sales' has both FormatString property and FormatStringDefinition property" (the K/M definition was not removed with its format); `REMOVEFILTERS` cannot mix columns of two tables in one call (separate calls). `check_model_metadata.ps1` does not detect the first problem; only a Desktop open does.

**Structural validation.** `check_model_metadata.ps1` PASS (197 columns, 97 MDX disabled); `powerbi-report-author validate` 0 errors (3 schema-unreachable warnings); bookmarks valid against schema 2.1.0; 0 integrity problems (275 visuals, 616 field references). The actual project opened with no report or model definition errors; only page switches and one hover were performed; `hasUnsavedChanges` false; closed without a save prompt; all 376 files under `powerbi/` hash-identical before and after the open.

**Object counts.** Measures 247 -> 248 (hidden 158 -> 159); tables, columns, relationships, hierarchies, calculation items, pages and visuals unchanged.

**State.** Service acceptance of this step is pending; the Calendar defect is open until the Service re-check. Step 36 is not complete. Outstanding Step 35 follow-ups (GitHub secret-scan confirmation, §9.45; base-theme redistribution terms, §9.42) and Step 37 technical debt are unchanged.

### 9.52 Matrix-wide heatmap formatting (Step 36.3.9, 2026-12-15)

**Service acceptance of Step 36.3.8** (user, private republication): **14 passed, 1 failed, 0 not tested.** The Calendar slicer behavior is accepted; all other changes are accepted except the heatmap: its colors looked normalized independently by frequency column.

**Safeguards.** Backup of `powerbi`, `docs`, README and a 376-file hash baseline before editing; Desktop closed before external edits; no refresh, no SQL change, no save, no commit, push or republication; the data cache is unchanged. Only `%2AMeasures.tmdl` changed under `powerbi/` (one line of DAX and the measure description); no report file changed.

**Confirmed root cause.** `Lifecycle Heatmap Color` finds the lowest and highest cell with the cell's own filters removed. Step 36.3.8 removed only `Param_PurchaseFrequency[Purchase Frequency]`. The matrix groups its columns by that column **and its sort column** (`Purchase Frequency Sort`), so the sort-column filter of the cell stayed in the context and restricted the scale to the cell's own column: each column was scaled from its own minimum to its own maximum. A query grouped by the label alone (the 36.3.8 test) did not show it; a query grouped like the matrix (label and sort column) reproduced it: with Customers, 41 (6+ orders), 24 and 67 (4 orders) were all the darkest shade while 3,198 was mid-blue. The recency side was already correct because `Recency Band Sort` is removed explicitly.

**Change.** One argument: `REMOVEFILTERS ( 'Param_PurchaseFrequency'[Purchase Frequency] )` became `REMOVEFILTERS ( 'Param_PurchaseFrequency' )` (the whole group table, in its own call: a call cannot mix columns of two tables). No measure was added. The matrix, the conditional-formatting entries, the legend, the nine swatches and the palette (#EEF4FC to #5B9BE0, linear) are unchanged. Equal minimum and maximum (a single populated cell, or all equal) gives the darkest shade through `DIVIDE ( ..., 1 )`; blanks are skipped by `MINX`/`MAXX`; zero and negative values are colored (`ISBLANK` is the only exclusion).

**Minimum and maximum detail cells, snapshot 2013-11-30, all territories** (grouped like the matrix, four recency rows by six groups, totals excluded):

| Metric | Minimum cell | Color | Maximum cell | Color |
|---|---|---|---|---|
| Customers | 3 (91-180 days, 5 orders) | #EEF4FC | 3,946 (181-365 days, 1 order) | #5B9BE0 |
| Net Sales | 879 (91-180 days, 5 orders) | #EEF4FC | 5,023,953 (181-365 days, 2 orders) | #5B9BE0 |
| Gross Profit | 468 (91-180 days, 5 orders) | #EEF4FC | 2,032,189 (0-90 days, 2 orders) | #5B9BE0 |

Color is monotonic in value across all 16 cells for each metric (for example Customers: 3,946 #5B9BE0, 3,198 #77ACE5, 2,853 #84B4E8, 1,845 #A9CAEF, 1,589 #B3D0F1, 1,392 #BAD5F2, 893 #CDE0F6, 528 #DAE8F8, 316 #E2EDFA, 102 #EAF2FB, 67 #ECF3FC, 41 #EDF3FC, 35 #EDF3FC, 24 #EDF4FC, 4 and 3 #EEF4FC), whatever the column. Identical values get identical colors: in Europe at the latest snapshot 190 customers in two different cells (0-90 days, 3 orders; Over 365 days, 1 order) are both #D8E7F8. Colors are blank for every row total, column total and the grand total (0 non-blank in the 11 total contexts: 4 row totals, 6 column totals, the grand total), and for blank cells.

**Context.** Colors recalculate with the filters: Europe (latest, Customers) minimum 4 and maximum 1,236 (#5B9BE0); all territories at 2013-06-30 (Net Sales) maximum 5,139,742 (Over 365 days, 1 order); Australia at 2012-06-30 (Customers) maximum 399; first snapshot 2011-01-31 has a single populated cell (158 customers) and receives the darkest shade; Australia selected in the Desktop slicer shows three group columns (empty groups drop out) with one scale. Equal range: two equal values give t = 1 (no division by zero). Negative and zero: no populated cell is negative or zero in the data, so the arithmetic was checked on a synthetic set (-50, 0, 100 give 0.000, 0.333, 1.000); the measure excludes only blanks.

**Unchanged.** Matrix values and totals (16,836 customers; 27,438,622 Net Sales; 11,279,092 Gross Profit; every cell as in §9.51), layout, six frequency groups, numeric formatting, selector, legend. Verified in Desktop for all three selector options.

**Performance** (cold cache, matrix query with row and column subtotals, sort columns, Net Sales and the heatmap color, 80 rows): 147 ms, 10.4 MB peak, 30 storage-engine queries (36.3.8: 266 ms and 4.1 MB for the first grid with the old scale logic; the established targets of tens to hundreds of milliseconds and tens of MB are kept).

**Structural validation.** `check_model_metadata.ps1` PASS; `powerbi-report-author validate` 0 errors. The actual project opened with no report or model definition errors; only a page switch was performed; `hasUnsavedChanges` false; closed without a save prompt; all 376 files hash-identical before and after the open.

**State.** Service acceptance of this step is pending. Step 36 is not complete. Outstanding Step 35 follow-ups (GitHub secret-scan confirmation, §9.45; base-theme redistribution terms, §9.42) and Step 37 technical debt are unchanged.

### 9.53 Power BI Service publication and Publish to web (Steps 36.4–36.5, 2026-12-15)

**Scope and evidence.** These are the report owner's results, reported to the assistant at the start of Step 36.6.1. They were not re-executed there, and the individual check lists are not reproduced in this repository.

| Item | Result | Date |
|---|---|---|
| Private Power BI Service publication | Complete | 2026-12-15 |
| Final heatmap Service validation (Step 36.3.9 acceptance) | 7 of 7 passed | 2026-12-15 |
| Publish to web | Complete | 2026-12-15 |
| Anonymous public validation of the published report | 16 of 16 passed | 2026-12-15 |
| Outstanding functional defects reported | None | 2026-12-15 |

**Public report.** [Interactive Power BI report](https://app.powerbi.com/view?r=eyJrIjoiNzc2ZTVkZTMtZDI4OC00ZmZhLWJmNmYtNjRlMTY5ZjUyY2ZlIiwidCI6IjBlYjM1ODE2LWZiZTItNGEzYy1iNjlkLTMwNTkwZjYxMDk1YiJ9). The link is a Publish to web address: it contains a resource key and the tenant identifier by design, and it gives anyone with the link read access without a Microsoft sign-in. Its address is also in the README.

**Hosting approach.** Static imported data; the fixed historical cutoff (2013-11-30) makes the published numbers stable; no scheduled refresh is required or documented as configured ([architecture.md](architecture.md) §11.7, [metrics.md](metrics.md) §4).

**Carried forward.** Two Service checks were left open by earlier steps: the Filters pane hidden in reading view (§9.37, §9.38) and the information buttons opening the hidden About page (§9.39). Whether the owner's checks included them is not recorded here; confirm if it matters. The report was frozen after acceptance: no analytical or design change followed.

### 9.54 Final screenshots, documentation and GitHub synchronization (Step 36.6.1, 2026-12-15)

**Scope.** Portfolio screenshots, README and documentation, targeted security follow-ups and release checks. No SQL, DAX, model, report-design, refresh, save, republication, public-embed or LinkedIn change. Historical reconciliation suites, DAX suites and manual Service tests were not rerun: the owner's Service and public results (§9.53) are the acceptance evidence.

**Baseline.** Last commit and `origin/main` were both `5591759`. 257 pending entries (189 modified, 61 deleted, 7 untracked) held the accepted Step 36.3.x remediation. A local backup outside the repository and a SHA-256 baseline of 573 files were taken before any change; accepted remediation changes were not restored or overwritten. Power BI Desktop was not running. Inventory recounted from the files:

| Object | Count |
|---|---|
| Report pages | 40 directories: 5 analytical, About (hidden), 34 tooltip pages |
| Tables · measures · columns | 33 · 248 · 197 |
| Relationships · hierarchies · calculation items | 14 · 5 · 23 |
| Native KPI cards (`cardVisual`, 242 wide) | 30 |
| Visual definitions | 275 (207 on analytical pages and About, 68 on tooltip pages) |
| Bookmarks | 5 |

**Screenshots.** All six report screenshots were recaptured from the final report. The enterprise model screenshot was kept (below).

| File (`assets/screenshots/`) | Dimensions | Size (bytes) |
|---|---|---|
| `executive-overview.png` | 2326 × 1366 | 250,355 |
| `product-performance.png` | 2326 × 1366 | 260,541 |
| `channel-territory-performance.png` | 2326 × 1366 | 227,995 |
| `customer-analytics.png` | 2326 × 1366 | 205,020 |
| `reseller-sales-force-analytics.png` | 2326 × 1366 | 206,205 |
| `about.png` | 2326 × 1366 | 260,338 |
| `enterprise-model.png` (kept) | 2031 × 1165 | 489,527, unchanged byte for byte |

- **Method.** A scratch copy of `powerbi/` was opened in Desktop, so the real project and its data cache were never opened; the report's own default state was captured (Month Ending *Latest*, YTD, Fiscal, hierarchies at the top level, nothing selected). Window and cropping details are in [report-design-standards.md](report-design-standards.md) (Portfolio screenshots). Canvas edges were checked on every capture; nothing was resized, resampled or upscaled.
- **Content reviewed.** Native KPI cards with variance labels; business-question subtitles; the Customer Purchase Frequency chart; the Recency by Frequency matrix, expanded, with matrix-wide heatmap colors; the Reseller page's MTD, QTD, YTD and R12M period slicer; hierarchies at their top level; About with both links and no selected tab. Numbers shown match the accepted state (for example Net Sales 22,199,966 and 14,375,515 for Reseller).
- **Not refreshed, not saved.** The copy's `hasUnsavedChanges` was false and it closed without a prompt; only the Desktop process started for the capture was closed.
- **Integrity.** After the session, 573 of 573 files were compared with the baseline: only the six screenshots differed; no file was added or removed.
- **Why the Model View image was kept.** It shows 32 of 33 tables and omits the calculated `Param_PurchaseFrequency` table. `diagramLayout.json` has no node for it and is changed only by Desktop; a new capture would need a Desktop save, which was out of scope. The README says so. Refresh both at the next intentional Desktop save.

**Security follow-ups.**

| Item | Result |
|---|---|
| Scanner | Gitleaks 8.30.1, default rules, redacted output; the portable build used in Step 35.5, zip SHA-256 matched the checksum file saved with the download; a planted fake token and key were detected first (2 rules), confirming that the scanner reports findings |
| Full Git history, 50 commits | 0 findings |
| Commit `5591759` (previously unscanned) | 0 findings |
| Working tree, 10.7 MB (includes every pending release file; git-ignored cache excluded by path) | 0 findings |
| Final staged release diff (725 KB, text and JSON; PNG images not scanned) | 0 findings, scanned before the commit |
| GitHub secret-scanning alerts and full history scan | **Not verifiable here:** the alerts endpoint returns 401 without authentication and the GitHub CLI is not installed. The unauthenticated repository API confirms only: public, MIT license, default branch `main`. Owner to confirm in the Security tab |
| Microsoft base theme redistribution terms | Unchanged and still unverified; accepted residual risk (§9.44) |

A clean scan does not guarantee that no secret exists: detection relies on known patterns and entropy, PNG images are not scanned as text, and GitHub-side content was not covered. Accepted residual risks (§9.42, §9.44, §9.45) are preserved, and Git history was not rewritten. The public report link is a deliberately public identifier and is not a secret.

**Release integrity checks.**

| Check | Result |
|---|---|
| `dax/validation/check_model_metadata.ps1` | PASS: 197 columns, 93 MDX dependencies checked, no violations |
| `powerbi-report-author validate` (report) | 0 errors, 3 warnings (schemas unreachable offline: report, bookmark and visual container; same as before) |
| Visual definitions | 275 of 275 parse |
| Page, bookmark, tooltip and visual references | 317 distinct identifiers resolved, 0 dangling; 5 bookmark files match the bookmark index |
| SQL, DAX validation suites, assets (theme, branding) | No change; only two validation runners are new (`run_kpi_card_checks.ps1`, `run_quota_card_checks.ps1`), both referenced by the documentation and containing no credentials |
| Data cache and machine settings | `.pbi/cache.abf` and `localSettings.json` are git-ignored and are not staged |

**Remaining limitations and technical debt.** Step 37 items (the two scrolling visuals, the Active Consumers composition flag, three stale DAX self-check expectations, the 11.3 s quota query, repeated quota rules and tier text) are unchanged and not started. The Model View image and layout omit `Param_PurchaseFrequency`. The data cache predates that calculated table, so Desktop shows a refresh banner on open. Publish to web is public. The deployment has not been reproduced on a clean machine.

**State.** Step 36.6.1 documentation and release are recorded here. Project closure follows in §9.55.

### 9.55 Final project closure (Step 36.6.3, 2026-12-15)

**Scope.** Documentation only: README, architecture and validation. No change to the report, semantic model, SQL, DAX, screenshots or the published Power BI report; Desktop stayed closed; no refresh; no historical suite rerun.

**Confirmed by the report owner (user-reported, not independently re-executed).**

| Item | Result |
|---|---|
| Anonymous public report validation | 16 of 16 passed (§9.53) |
| Final GitHub README and screenshots | Approved |
| GitHub secret scanning | 0 open and 0 closed alerts; GitHub displays "No secrets found" |
| LinkedIn Projects entry | Completed, with the public interactive report link and a custom thumbnail |

**Limit of the secret-scanning evidence.** The owner's GitHub screenshot confirms alert status. It does not independently establish that GitHub's full-history scan completed, and Gitleaks (§9.54) remains the only scan whose coverage is recorded here. Neither guarantees that no secret exists.

**Launch.** The portfolio launch date is **2026-12-15**. LinkedIn promotion is limited to the Projects section by the owner's preference; no Featured section entry or announcement is planned.

**Preserved limitations and residual risks.** Unchanged and not re-assessed: unverified redistribution terms for the Microsoft base theme (§9.44); redacted identifiers in historical commits (§9.42); no clean-machine deployment reproduction; Model View image and `diagramLayout.json` omit `Param_PurchaseFrequency`; data cache predates that table; Publish to web is public and its link carries a resource key and tenant identifier; the report is a static snapshot with no scheduled refresh; the source-data and comparability limitations in the README.

**Step 37.** Performance optimization and technical debt (the two scrolling visuals, the Active Consumers composition flag, three stale DAX self-check expectations, the 11.3 s quota query, repeated quota rules and tier text) stay **deferred and optional**; none is approved or started.

**Step 36 is closed. The AdventureWorks portfolio is complete.**

## 10. Approved exceptions

**Best-practice findings accepted by design (Step 32.1, user decision 2026-12-13).** These are not defects and are not remediated to improve Measure Killer or best-practice ratings. Evidence: §9.34.

| Rule (tool) | Count | Why it is accepted |
|---|---|---|
| Provide format string for measures (model) | 72 | Every flagged measure returns text (labels, notes, hex colours); a numeric format string does not apply |
| Date columns formatted `dd-MM-yyyy` (model) | 22 | The project standard is ISO `yyyy-mm-dd` |
| Percentages with explicit negative format sections (model) | 16 | `#,0.0%` already formats negatives correctly |
| Mark primary keys (model) | 6 | Little practical benefit in Import mode; relationships are validated (G2) |
| Set `IsAvailableInMdx` to false (model) | 6 | **Must not be applied:** the flagged columns are field-parameter group-by columns, which the engine needs (§8 BPA-02, CLAUDE.md) |
| Tables without relationships; calculated tables (model) | 5; 5 | Disconnected parameter tables by design; each is small and static |
| Use `DIVIDE` (model) | 4 | Each divides by a non-zero constant |
| Relationship columns should be integers (model) | 2 | Date-typed relationships to the marked date table by design |
| Star schema; minimize Power Query transformations (model) | 1; 1 | Generic finding; `Param_AsOfDate` adds one label step to a small table |
| Remove unused DAX variables (model) | 1 | `Channel Trend Title`; retained unchanged by decision |
| Data columns must have a source column (model) | 1 | `Calc_Comparison[Comparison]`; the calculation group is retained unchanged and works in Desktop |
| Charts use theme colours (report) | 191 | Brand colours are applied per visual as specified in [report-design-standards.md](report-design-standards.md) §2; theme migration is a Step 37 candidate |
| More than 20 visuals per page (report) | 5 | Counts include header shapes, logo, buttons and the page navigator (39–49 objects per page) |
| More than 6 objects per visual (report) | 6 | Scorecard matrices and scatter charts need their fields |
| Page height above 720 px (report) | 5 | Pages use the approved 1600 × 940 canvas and do not scroll |
