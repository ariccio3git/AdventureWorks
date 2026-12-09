# Validation Framework

How the Phase 1 solution is validated, layer by layer, and where results are recorded. Architecture is in [architecture.md](architecture.md); business rules in [metrics.md](metrics.md); source evidence in [data-discovery.md](data-discovery.md).

**Status:** framework approved. **Gate G1 executed 2026-12-09** (§9, §9.1). **Gate G2 executed 2026-12-09** (§9.2): required tests passed; one deliverable check (reopening the saved PBIP in Power BI Desktop) is pending. Tests for later gates (G3–G5) remain **Planned** until a result is recorded in §9 with evidence.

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
| CFG-03 | Every rule, event and metric row has an approval or qualification status; inactive rules are ignored | Pass |

### 3.1 SQL script map

| Script | Runs now? | Covers |
|---|---|---|
| `sql/validation/01_source_validation.sql` | **Yes** (source only, read-only) | KEY-01; source-side preconditions for KEY-02, KEY-03, KEY-04 (`PRE-*`); NA territory; date dimension; source baselines for SRC-01/02 |
| `sql/validation/10_reporting_validation.sql` | Executed 2026-12-09 (×2) | SRC-01..04, KEY-01c, KEY-02..06, DATE-01..03, CFG-01..03 (expected values from original warehouse tables) |
| `sql/validation/20_performance_baseline.sql` | Executed 2026-12-09 (×3) | PERF-01 (PERF-02 actual plans captured via `SET STATISTICS XML`) |
| `sql/validation/30_kpi_reconciliation.sql` | Executed 2026-12-09 | Independent reconciliation of the six primary KPIs at every channel × calendar-year / fiscal-year cell (satisfies the SQL-layer part of BASE-01; the model-level BASE tests were run for G2, see below) |
| `sql/validation/40_model_reconciliation.sql` | Executed 2026-12-09 | G2 independent reconciliation: all nine base measures in 8 filter contexts plus empty contexts, and non-additive distinct counts, computed from the original warehouse tables only (not the views). Compared with DAX results in §9.2 |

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

| ID | Check | Expected |
|---|---|---|
| CMP-01 | Displaced-posting test over every selectable month-end, all periods, both calendar types | Affected windows match discovery §11.6 exactly; none at 2013-11-30 |
| CMP-02 | Each of the six KPIs: PY window value with and without the displaced postings | Determines affected KPIs; result recorded per KPI |
| CMP-03 | Reseller Daily and WTD: variance suppressed for Reseller-only and combined selections; Internet-only follows normal rules | Pass |
| CMP-04 | Channel scope uses the channel selection, not row presence | Pass |
| CMP-05 | Coverage boundaries by channel: suppression only where a window extends outside them | Pass, once boundaries are approved |
| CMP-06 | Composition warning: Internet included, CY after and PY before 2012-12-28, sensitive metrics only; variance still shown | Pass |
| CMP-07 | Precedence: one status per cell; multiple warnings de-duplicated and consistent | Pass |
| NULL-01 | No qualifying transactions → blank actuals; genuine zeros preserved | Pass |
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
- **Historical coverage and anomaly rules:** coverage boundaries are NULL and inactive; the displaced-posting and coverage suppression rules are inactive pending validation (CMP-02, CMP-05) and approval. Only their metadata and activation state were checked (CFG-03a..d), not their behavior.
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
