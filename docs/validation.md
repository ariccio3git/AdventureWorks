# Validation Framework

How the Phase 1 solution is validated, layer by layer, and where results are recorded. Architecture is in [architecture.md](architecture.md); business rules in [metrics.md](metrics.md); source evidence in [data-discovery.md](data-discovery.md).

**Status:** framework approved. **Gate G1 executed 2026-12-09** (§9, §9.1). **Gate G2 executed 2026-12-09** (§9.2): all required tests passed, including reopening the saved PBIP. **Gate G3 executed 2026-12-09** (§9.3): **conditionally passed** (approved 2026-12-09); model-side tests passed; ASOF-03 pending an approved cutoff change; the report-side parts of ASOF-02 and ASOF-04 move to RPT-01. **Gate G4 executed 2026-12-09** (§9.5) under the warning-only policy: **passed**, including the reopened PBIP. G5 tests remain **Planned** until a result is recorded in §9 with evidence.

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
| PARAM-02 | `Param_KPI` field parameter works with `Calc_Comparison` in the preferred matrix layout and alternative orientations | Pass |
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

## 9. Results log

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

## 10. Approved exceptions

None.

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
| 2026-12-09 | G3 | ASOF-03 | **Pending** | Needs an approved cutoff change in `config.ReportingCutoff` and a refresh, which this milestone may not make. Partial evidence: the cutoff comes only from `Config_ReportingCutoff`; no measure or calculation item contains a year literal, a literal `DATE()`, `TODAY` or `NOW` (metadata scan) |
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

**Totals:** 16 required G3 test IDs (TI-01..10, ASOF-01..04, CTX-01..02): **15 passed** (ASOF-02 and ASOF-04 model side only), **1 pending** (ASOF-03), **0 failed**. Supplementary checks: 64/64 self-checking DAX tests passed (44 in file 10, 20 in file 12). G2 regression passed.

**Run history (complete):** the first run of file 10 had 4 failures (ASOF-B4, PARAM-D5, TI-07b, TI-07c). They were test-design errors: those tests read the KPI through a query-scoped wrapper measure, which correctly passes through untransformed. The tests were rewritten to reference the KPI directly, and the wrapper behavior became test CTX-02h. No model change was needed. The first SQL script version was correct but slow (392 s); it was restructured (window days, context membership, one hash-join hint) and produced identical output.

**G3 limitations and notes (carried forward):**
- **Comparability not applied (G4):** every Var and Var % is unguarded. Reseller Daily and WTD variances and variances across the displaced-posting, coverage or composition boundaries are validation-only results, not approved business comparisons ([architecture.md](architecture.md) §7.5, §14).
- **Zero PY:** no context in the data has a PY of exactly zero, so the zero branch of the `PY > 0` guard is verified only by review and the negative-PY cases.
- **Partial-month R12M** is deferred: non-month-end As Of Dates have no R12M window (blank).
- **Interim formats:** Gross Margin % Var displays with `%` (value is percentage points); catalog-driven formats and N/A, N/M display items come in Milestones 4–5.
- **Matrix totals:** a period total shows the default YTD window and an item total shows the all-history base value; report visuals must disable those totals.
- **Report-side checks** (reset bookmark, locked profile filter) are carried to RPT-01; ASOF-03 needs an approved configuration change.
- **`database.tmdl`:** the MCP export also wrote the Desktop session database ID, `compatibilityMode: powerBI` (Desktop default) and `language: 1033` (the model culture, en-US). None is a required setting, so the file was restored to its committed version before commit (approved); compatibility level 1606 unchanged.
- **Performance** is a baseline, not optimized. The KPI-card shape (1.9 s cold) is the main candidate for PERF-05.

**G3 status: CONDITIONALLY PASSED** (approved for commit 2026-12-09) for the model-side required tests, with ASOF-03 **pending** an approved cutoff change and the report-side parts of ASOF-02 and ASOF-04 carried to RPT-01. No exceptions requested. G4 (comparability) may start once its own prerequisites (coverage boundaries, displaced-posting KPI validation) are approved.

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
