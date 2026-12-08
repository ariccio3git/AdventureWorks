# Validation Framework

How the Phase 1 solution is validated, layer by layer, and where results are recorded. Architecture is in [architecture.md](architecture.md); business rules in [metrics.md](metrics.md); source evidence in [data-discovery.md](data-discovery.md).

**Status:** framework approved. **No test has been executed.** Every test below is **Planned** until a result is recorded in §9 with evidence.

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

No tests have been executed.

| Date | Gate | Test IDs | Environment | Result | Evidence | Notes |
|---|---|---|---|---|---|---|

## 10. Approved exceptions

None.
