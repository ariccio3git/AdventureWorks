# Enterprise Metric Definitions

Reusable definitions and calculation rules for every report on this project. Report behavior is in `docs/specs/`; evidence is in [data-discovery.md](data-discovery.md).

Content is **stakeholder-approved** unless labeled **Proposed** (awaiting approval) or **Open** (undecided). Definitions remain **subject to source validation**. Nothing is implemented or reconciled yet.

## 1. Sources

| Channel | Fact table (order-line grain) | Purchasing entity |
|---|---|---|
| Internet | `FactInternetSales` | Consumer (`DimCustomer`) |
| Reseller | `FactResellerSales` | Reseller business (`DimReseller`) |

"Sales Channel" has no source column; the fact table determines it. Periods use **order date** (**Proposed**; due and ship dates also exist).

## 2. Metrics

| Metric | Role | Definition and source mapping | Aggregation |
|---|---|---|---|
| Net Sales | Primary KPI | Sales after discounts, excluding tax and freight: `SUM(SalesAmount)` | Additive |
| Gross Profit | Primary KPI | Net Sales − Standard Product Cost | Additive; negative values are valid and preserved |
| Gross Margin % | Primary KPI | Gross Profit ÷ Net Sales | Recalculate from totals at every level. Blank when Net Sales is zero (**Proposed**) |
| Orders | Primary KPI | Distinct `SalesOrderNumber` | Distinct count; not additive across products, categories or overlapping periods |
| Units Sold | Primary KPI | `SUM(OrderQuantity)` | Additive |
| Active Customers | Primary KPI | Distinct purchasing entities in the period: Active Consumers + Active Resellers | Distinct count; never summed across periods or categories |
| Active Consumers | Supporting | Distinct `FactInternetSales.CustomerKey` | Distinct count |
| Active Resellers | Supporting | Distinct `FactResellerSales.ResellerKey` | Distinct count |
| Standard Product Cost | Supporting | `SUM(TotalProductCost)` | Additive |

- Gross Profit and Gross Margin % are **standard-cost based**, not actual or accounting profit. Net Sales is not accounting revenue.
- **Currency:** the source reporting currency is unconfirmed ([data-discovery.md](data-discovery.md) §11.3). Show monetary values **without currency symbols or codes** until it is verified. Perform no conversion.
- Identify a purchasing entity by entity type plus key (**Proposed**). The two key spaces are independent.
- A "qualifying" purchasing entity has at least one order line in the period (**Proposed**).

### Under consideration (not approved for implementation)

| Metric | Proposed formula |
|---|---|
| Average Order Value | Net Sales ÷ Orders |
| Units per Order | Units Sold ÷ Orders |
| Average Selling Price | Net Sales ÷ Units Sold |
| Discount Amount | `SUM(DiscountAmount)` |
| Discount % | Discount Amount ÷ `SUM(ExtendedAmount)` |

## 3. Reporting calendar

- Fiscal and Calendar reporting are supported; **Fiscal** is the default.
- Fiscal year: July 1 to June 30, named for its **ending** year (July 2013–June 2014 is **FY2014**).
- Business week: **Monday to Sunday**.
- Derive these attributes from the date. Source `FiscalYear` is defective, and source weekdays start on Sunday.

| Attribute | Derivation |
|---|---|
| Fiscal year | Calendar year, plus 1 for July–December |
| Fiscal period | July = P01 through June = P12 |
| Fiscal quarter | Q1 = P01–P03, Q2 = P04–P06, Q3 = P07–P09, Q4 = P10–P12 |

## 4. Effective reporting date

- All calculations are relative to one **effective As Of Date**.
- Its default is a **centrally maintained, approved reporting cutoff**: currently **2013-11-30** (FY2014 Q2 P05).
- Users may select an earlier historical date, never later than the cutoff. Granularity is set per report:

| Report | Date selection | Earliest | Partial months |
|---|---|---|:-:|
| Executive Overview | Month-end only | 2012-12-31 | No |
| Reseller Sales Performance (future) | Month-end only | Not yet defined | No |
| Internet Sales Performance (future) | Daily | Not yet defined | Yes |

- The semantic model keeps **daily** transaction detail and a daily Date dimension.
- Month-end selection does not prove that the source is complete ([data-discovery.md](data-discovery.md) §11.7).
- Never use `TODAY()` or `GETDATE()`, and do not infer completeness from the latest transaction date.
- All source transactions are retained, including those after the cutoff.
- The earliest selectable date does not guarantee that every comparison is valid (§8).

**Why 2013-11-30:** it is the latest month-end covered by both channels; December 2013 has no reseller sales and January 2014 has no bike sales. The cutoff is an approved reporting boundary, **not proof of completeness**, which the source cannot provide.

### Missing data

- Report recorded transactions up to the approved cutoff.
- Return **blank** where no qualifying transactions are recorded.
- Preserve legitimate calculated zero values.
- Never claim verified completeness: the source cannot distinguish zero activity from missing data.

## 5. Reporting periods and prior-year alignment

Current year (CY) periods end on the effective date and **never include later transactions**. Executive Overview, Internet Sales Performance and Reseller Sales Performance each offer all six periods. **Date selection granularity (§4) and reporting period granularity are independent:** a month-end report still offers Daily and WTD, relative to the selected month-end.

Reseller orders are recorded on only one or two dates a month, so reseller Daily and WTD are often blank ([data-discovery.md](data-discovery.md) §11.1). The source does not establish why; do not assume that sales accumulate during the month before being recorded.

### Month-end and partial-month alignment

Applies to MTD, QTD, YTD, R12M and historical trends:

- A **completed month** (effective date is a month-end) compares with the equivalent prior-year **month-end**, including leap years: 2013-02-28 compares with 2012-02-29.
- A **partial month**, only in reports that allow one (§4), compares equivalent elapsed dates.
- At month-ends, R12M is twelve whole months for CY and for PY. Partial-month R12M boundaries are deferred to the Internet Sales Performance design.

| Period | CY range | Prior year (PY) alignment | At 2013-11-30 (Fiscal): CY / PY |
|---|---|---|---|
| Daily | Effective date | Same weekday, 364 days earlier | 11-30 / 2012-12-01 |
| WTD | Monday to effective date | Same weekdays, 52 weeks earlier | 11-25–11-30 / 2012-11-26–12-01 |
| MTD | Month start to effective date | Same calendar dates | November 2013 / November 2012 |
| QTD | Quarter start to effective date | Equivalent quarter-to-date | Oct–Nov 2013 / Oct–Nov 2012 |
| YTD | Fiscal or calendar year start to effective date | Equivalent year-to-date | Jul–Nov 2013 / Jul–Nov 2012 |
| R12M | 12 months ending on effective date | Equivalent 12 months a year earlier | Dec 2012–Nov 2013 / Dec 2011–Nov 2012 |

Fiscal and calendar quarters share boundaries, so Calendar Type does not change QTD ranges.

## 6. Trend series

| Series | Values | PY shown | Distinct counts and ratios |
|---|---|---|---|
| Monthly CY vs PY | Each month's own value | Full prior year | Within the month |
| Trailing 12 Months | Each of the most recent 12 months' own value | Equivalent month a year earlier | Within the month |
| Cumulative YTD | Year start through each month | Full prior year | Recalculated over the elapsed range; never summed |

- **Trailing 12 Months** is a monthly series; **R12M** is one aggregate over 12 months.
- CY stops at the effective date. Month-end reports therefore show completed months only; reports that allow partial months include the current partial month.
- Variances compare **equivalent elapsed periods only**. A full PY month or year shown for context is not the variance base.

## 7. Variance standards

| Case | Absolute variance | Relative variance |
|---|---|---|
| Valid CY and PY, PY > 0 | CY − PY | (CY − PY) ÷ PY |
| PY zero or negative | CY − PY | Blank; display **N/M** where appropriate |
| PY missing | Blank | Blank; display **N/A** where appropriate |
| CY missing | Blank | Blank |
| Known non-comparable window (§8) | Blank; CY and PY still shown | Blank |
| **Gross Margin %** | Difference in **percentage points** | Not applicable |

- Absolute variance requires valid comparable periods.
- A calculated zero from recorded transactions is a value, not missing data.
- **Exactly zero is neutral.** Otherwise, favorable or unfavorable follows each metric's business meaning. For the six primary KPIs, an increase is favorable.
- No performance thresholds or business targets are applied.

## 8. Comparability

**Principles**
- Show valid recorded CY and PY actuals for all six periods. Never suppress an actual solely because its comparison may mislead; safeguards act on variances.
- Safeguards are centralized in the shared semantic model.
- Preserve every recorded transaction date. Do not correct the suspected 2011 reseller postings without verified source evidence.
- Resolve calendar causes first, using the alignment rules in §5. Only then consider suppression.
- Evaluate comparability by **channel, metric, reporting period and effective date**. Do not suppress unaffected comparisons.
- For a known non-comparable window: keep the recorded CY and PY values, blank the absolute and relative variances (including percentage points), and show a contextual warning.

Evidence: [data-discovery.md](data-discovery.md) §11.

| Condition | Applies when | Warning | Variance |
|---|---|:-:|---|
| Displaced 2011 reseller postings: fiscal YTD | Reseller included, effective date 2012-12-31 to 2013-06-30 | ✓ | **Blank** |
| Displaced 2011 reseller postings: R12M | Reseller included, effective date 2013-02-28, 04-30, 06-30 or 07-31 | ✓ | **Blank** |
| Displaced 2011 reseller postings: trends | Reseller included and the PY point's postings do not match its dates: monthly points February–August 2011; cumulative points per the same test | ✓ | **Blank** |
| Partial-month reseller reporting | Reseller data in a partial month. None of the three reports in §4 allows this; it applies if a later report does | ✓ | Shown |
| Internet order composition change (from 2012-12-28) | Internet included, CY after the change and PY before it: Orders, Units Sold, Active Customers | ✓ | Shown |
| Reseller posting concentration | Reseller included | ✓ | Shown |
| Incomplete history | A window starts before 2011-01-01 (no R12M or PY window does from 2012-12-31) | ✓ | **Blank** (**Proposed**) |

An Internet-only context is unaffected by the reseller conditions.

**Open (architectural design and validation):** metric-specific comparability rules, including which of the six primary KPIs are non-comparable in an affected window (the distortion has been measured for Net Sales only), and whether any reseller Daily or WTD comparison with values on both sides is non-comparable. Where either side has no recorded transactions, §7 already leaves the variance blank.
