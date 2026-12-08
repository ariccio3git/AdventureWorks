# Phase 1 Architecture

Decisions for the Phase 1 reporting solution and its first report, **Executive Overview**. Evidence is in [data-discovery.md](data-discovery.md); section references (§) point there.

## 1. Data sources

| Decision | Rationale |
|---|---|
| `AdventureWorksDW2025` is the primary reporting source | Dimensional structure with consistent core sales data (§7) |
| `AdventureWorks2025` is reserved for Phase 2 analytics engineering and ETL | Keeps Phase 1 focused on reporting. Its date ranges are not assumed to align with the warehouse |
| Both original databases are preserved unchanged | They are the reference for reconciliation |

## 2. Business scope

**In scope:** Net Sales, Standard Product Cost, Gross Profit, Gross Margin %, orders and order volume, customers, products and categories, sales channels, sales territories, historical performance and year-over-year (YoY) comparison.

**Deferred:**

| Area | Supporting limitation |
|---|---|
| Sales quotas and targets | Reseller reps only; quarterly to Q3 2013; 2011 quarter labels displaced (§6) |
| Financial accounting and budgets | Budget ends November 2011; revenue accounts do not match sales facts in a plain sum, and account rollups are not yet applied (§9) |
| Inventory | Negative balances and carried-forward values after January 2014 (§7) |
| Employee analytics | Sales activity exists for reseller reps only; `CurrentFlag` is unreliable (§7) |

This narrows the model scope suggested in discovery §10, which included quota and the employee dimension.

## 3. Reporting date

**Decision:** the initial default As Of Date is **2013-11-30**.

**Rationale:**
- It is the latest month-end covered by both sales channels (internet to 2014-01-28, reseller to 2013-11-29).
- December 2013 has no reseller sales, and January 2014 has no bike sales, so later dates misstate the business.

**This is a reporting assumption, not verified ETL completeness.** The source provides no load or completeness metadata.

**Rules:**
- Keep all source transactions in the model, including those after the As Of Date. Default executive views are bounded by it; the data is not filtered away.
- Define the As Of Date once. Measures reference that definition and never contain the date.
- Do not use `TODAY()`, `GETDATE()` or the last date in `DimDate`.

## 4. Reporting calendar

**Decisions:**
- Support both calendar and fiscal reporting, with the **July–June fiscal calendar** as the executive default.
- Name fiscal years for their **ending** year: July 2013–June 2014 is **FY2014**.
- The As Of Date, 2013-11-30, is **FY2014 Q2 P05**. Fiscal year-to-date is July–November 2013 (FY2014 P01–P05).
- Do not use `DimDate.FiscalYear` as supplied: it switches from ending-year to starting-year naming on 2011-01-01 (§4, query A16).
- Derive fiscal year, quarter and period from the date in the future reporting layer. Leave the source data unchanged.

| Fiscal attribute | Derivation from the date |
|---|---|
| Fiscal year | Calendar year, plus 1 for July–December |
| Fiscal period | July = P01 through June = P12 |
| Fiscal quarter | Q1 = P01–P03, Q2 = P04–P06, Q3 = P07–P09, Q4 = P10–P12 |

## 5. Metric terminology

Use **Net Sales**, not "Revenue": these are order-line sales, not recognized accounting revenue. All definitions are **proposed** until reconciled.

| Metric | Proposed definition |
|---|---|
| Net Sales | `SalesAmount`; excludes tax and freight |
| Standard Cost | `TotalProductCost` |
| Gross Profit | Net Sales − Standard Cost |
| Gross Margin % | Gross Profit ÷ Net Sales, computed from totals |

- **Discount treatment (checked):** on every line of both sales facts, `DiscountAmount = ExtendedAmount × UnitPriceDiscountPct` and `SalesAmount = ExtendedAmount − DiscountAmount` (0.01 tolerance). Net Sales is therefore after discount. Only reseller lines carry discounts.
- Gross Profit is **standard-cost based** and must be labeled so. It is not actual or accounting profit.
- Order and customer metrics are not yet defined (questions 3 and 4).

## 6. Solution architecture

| Decision | Rationale |
|---|---|
| One reusable Power BI semantic model | Consistent definitions across reports |
| PBIP format under source control | Reviewable model and report changes |
| No reporting views or other objects in either source database | Preserves both originals |
| A SQL reporting layer only where justified; if so, consider a separate `AdventureWorks_Reporting` database | Avoids unneeded database objects. The need is decided during semantic model architecture; the database is not created now and would need explicit approval |
| Consistent enterprise report theme and design standards | Reports read as one product |
| Independent SQL-to-DAX reconciliation | Evidence that measures are correct |
| Analyze territory using the sales fact's territory key | Consistent with customer and reseller geography (§5) |

**Not yet decided:** whether internet and reseller sales are combined into one fact table or kept separate.

## 7. Limitations affecting the default view

Fiscal year-to-date P01–P05, FY2014 (July–November 2013) against FY2013 (July–November 2012):

| Measure | FY2013 | FY2014 |
|---|---:|---:|
| Net Sales, both channels | 13.21M | 22.20M |
| Reseller Gross Profit | 441,724 | −17,874 |
| Internet orders | 1,446 | 9,943 |

- **Internet order growth requires further investigation.** Order composition changed between these periods (1.04 lines per order in calendar 2012, 2.48 in calendar 2013, §7). Until validated, do not present the order growth as equivalent underlying business growth; the same caution applies to average order value.
- **Reseller Gross Profit is negative** in the default period. Report it as calculated: valid source transactions are not suppressed, adjusted or excluded to improve reported performance.
- **Older history is distorted.** Date displacement in 2011 (§6) moves a June 2011 reseller batch to July 1, from FY2011 into FY2012. The only complete fiscal years for both channels are FY2012 and FY2013.
- **Currency is unconfirmed.** Amounts appear to be in one currency, probably USD (§7).
- **Sample data.** Findings describe fictional data and cannot be verified against a real business.

## 8. Open questions

1. As Of Date mechanism: derived from data or a maintained setting? **Recommended:** derive it as the month-end of the earlier of the two channels' latest order dates, which gives 2013-11-30 and meets the data-aware requirement in `CLAUDE.md`.
2. Combined or separate sales facts?
3. What counts as a "customer": individuals, resellers, or both, and shown together or apart?
4. How are orders and order volume defined (order count, units, or both)?
5. May amounts be labeled USD?
6. How much of the internet order growth reflects the change in order composition rather than underlying demand?
7. Is a SQL reporting layer needed? To be decided during semantic model architecture.
