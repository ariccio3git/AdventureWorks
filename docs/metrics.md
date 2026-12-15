# Enterprise Metric Definitions

Reusable definitions and calculation rules for every report on this project. Report behavior is in `docs/specs/`; evidence is in [data-discovery.md](data-discovery.md).

Content is **stakeholder-approved** unless labeled **Proposed** (awaiting approval) or **Open** (undecided). Implementation status (2026-12-13): the approved metrics and the date, period, trend, variance and comparability rules are implemented in the semantic model and used by the five report pages. Implementation: [architecture.md](architecture.md) §5 and §7; validation scope and results: [validation.md](validation.md). Metrics listed as under consideration are not implemented.

## 1. Sources

| Channel | Fact table (order-line grain) | Purchasing entity |
|---|---|---|
| Internet | `FactInternetSales` | Consumer (`DimCustomer`) |
| Reseller | `FactResellerSales` | Reseller business (`DimReseller`) |

"Sales Channel" has no source column; the fact table determines it. Both channels are combined in one sales fact ([architecture.md](architecture.md) §7). Periods use **order date**; due and ship dates also exist and are deferred.

## 2. Metrics

| Metric | Role | Definition and source mapping | Aggregation |
|---|---|---|---|
| Net Sales | Primary KPI | Sales after discounts, excluding tax and freight: `SUM(SalesAmount)` | Additive |
| Gross Profit | Primary KPI | Net Sales − Standard Product Cost | Additive; negative values are valid and preserved |
| Gross Margin % | Primary KPI | Gross Profit ÷ Net Sales | Recalculate from totals at every level. Blank when Net Sales is zero |
| Orders | Primary KPI | Distinct `SalesOrderNumber` | Distinct count; not additive across products, categories or overlapping periods |
| Units Sold | Primary KPI | `SUM(OrderQuantity)` | Additive |
| Active Customers | Primary KPI | Distinct qualifying purchasing entities in the period: Active Consumers + Active Resellers | Distinct count; never summed across periods or categories |
| Active Consumers | Supporting | Distinct `FactInternetSales.CustomerKey` | Distinct count |
| Active Resellers | Supporting | Distinct `FactResellerSales.ResellerKey` | Distinct count |
| Standard Product Cost | Supporting | `SUM(TotalProductCost)` | Additive |
| Average Selling Price | Supporting (approved 2026-12-10) | Net Sales ÷ Units Sold | Ratio of aggregated amounts at every level. Blank when no units are recorded |
| Gross Profit per Unit | Supporting (approved 2026-12-10) | Gross Profit ÷ Units Sold (standard-cost based) | Ratio of aggregated amounts at every level; negative values are valid |
| Average Order Value | Supporting (approved 2026-12-11) | Net Sales ÷ Orders | Ratio of aggregated amounts at every level, never an average of order values. Orders are distinct order numbers, so the combined-channel value is total Net Sales over total distinct orders. Favorable direction **Neutral** (reflects order and channel mix). Inherits the Orders warnings |

- Gross Profit and Gross Margin % are **standard-cost based**, not actual or accounting profit. Net Sales is not accounting revenue.
- **Currency:** the source reporting currency is unconfirmed ([data-discovery.md](data-discovery.md) §11.3). Show monetary values **without currency symbols or codes** until it is verified. Perform no conversion.
- A purchasing entity is identified by **entity type plus key** (type-qualified business identity). The two key spaces are independent.
- A **qualifying** purchasing entity has at least one recorded order line in the evaluation window. Entities without qualifying sales, including other rows of the customer or reseller dimension, are not counted.

### Under consideration (not approved for implementation)

| Metric | Proposed formula |
|---|---|
| Units per Order | Units Sold ÷ Orders |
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
- With no date selected, the effective date is the approved cutoff. A reset restores that default.
- Users may select an earlier historical date, never later than the cutoff. Granularity is set per report:

| Report page | Date selection | Earliest | Partial months |
|---|---|---|:-:|
| Executive Overview (also Product Performance, Channel & Territory Performance) | Month-end only | 2012-12-31 | No |
| Customer Analytics | Month-end only (Executive Overview profile) | 2012-12-31 | No |
| Reseller & Sales Force Analytics | Month-end only (Executive Overview profile) | 2012-12-31 | No |

The standalone Internet Sales Performance (daily selection) and Reseller Sales Performance pages were eliminated on 2026-12-11 (roadmap: [architecture.md](architecture.md) §12).

- The semantic model keeps **daily** transaction detail and a daily Date dimension.
- Month-end selection does not prove that the source is complete ([data-discovery.md](data-discovery.md) §11.7).
- Never use `TODAY()` or `GETDATE()`, and do not infer completeness from the latest transaction date.
- All source transactions are retained, including those after the cutoff.
- The earliest selectable date does not guarantee that every comparison is valid (§8).

**Published report (2026-12-15).** The Power BI Service copy and the Publish to web report use this same fixed cutoff and a static imported snapshot, so no scheduled refresh is required ([architecture.md](architecture.md) §11.7).

**Why 2013-11-30:** it is the latest month-end covered by both channels; December 2013 has no reseller sales and January 2014 has no bike sales. The cutoff is an approved reporting boundary, **not proof of completeness**, which the source cannot provide.

### Missing data

- Report recorded transactions up to the approved cutoff.
- Return **blank** where no qualifying transactions are recorded.
- Preserve legitimate calculated zero values.
- Never claim verified completeness: the source cannot distinguish zero activity from missing data.

## 5. Reporting periods and prior-year alignment

Current year (CY) periods end on the effective date and **never include later transactions**. Every page offers all six periods. **Date selection granularity (§4) and reporting period granularity are independent:** a month-end report still offers Daily and WTD, relative to the selected month-end.

Reseller orders are recorded on only one or two dates a month, so reseller Daily and WTD are often blank ([data-discovery.md](data-discovery.md) §11.1). The source does not establish why; do not assume that sales accumulate during the month before being recorded.

### Month-end and partial-month alignment

Applies to MTD, QTD, YTD, R12M and historical trends:

- A **completed month** (effective date is a month-end) compares with the equivalent prior-year **month-end**, including leap years: 2013-02-28 compares with 2012-02-29.
- A **partial month**, only in reports that allow one (§4), compares equivalent elapsed dates.
- At month-ends, R12M is twelve whole months for CY and for PY. Partial-month R12M boundaries are deferred: no planned page allows partial months.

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
- In a partial month (not possible in Executive Overview), **Trailing 12 Months compares the same elapsed days**: the PY point covers the equivalent elapsed PY dates, not the full PY month (stakeholder-approved 2026-12-09).

## 7. Variance standards

| Case | Absolute variance | Relative variance |
|---|---|---|
| Valid CY and PY, PY > 0 | CY − PY | (CY − PY) ÷ PY |
| PY zero or negative | CY − PY | Blank; displayed **N/M** |
| CY or PY missing (no qualifying transactions) | Blank; displayed **N/A** | Blank; displayed **N/A** |
| **Gross Margin %** | Difference in **percentage points** | Not applicable |

- Every mathematically valid variance is shown. Comparability conditions add warnings (§8) and never blank or change a value.
- Unavailable numeric results remain **blank**. Separate display logic shows N/A and N/M; numbers are never replaced with text or zero.
- A calculated zero from recorded transactions is a value, not missing data. Return blank when no qualifying transactions exist.
- **Exactly zero is neutral.** Otherwise, favorable or unfavorable follows each metric's business meaning. For the six primary KPIs, an increase is favorable.
- No performance thresholds or business targets are applied.

### Product change and share (approved 2026-12-10)

- **Net Sales Change** = current-period Net Sales − prior-period Net Sales, treating a product with no sales in one period as **zero**, so product changes add up to the total change. It is additional to Var and Var %, which are unchanged.
- Zero is substituted only when the **comparison period is valid**: both windows are defined and inside accepted coverage for every selected channel, no selected channel has recorded sales in only one of the two windows, and at least one has sales in both. Otherwise Change is blank.
- **Territory Net Sales Change** (Step 36.3.7) is the same difference per sales region for the *Regional Sales Gains and Declines* chart. The period-validity rule (coverage; every selected channel with sales in both windows) is evaluated over the whole slicer selection, not within each region, so a region with no sales in one channel in one window is not excluded and the regional changes add up to the total change.
- **Product Status** (product level, valid comparisons only): **Current Period Only**, **Prior Period Only**, **Both Periods**.
- **Net Sales Share %** = a product's (or group's) current-period Net Sales ÷ current-period Net Sales of all products in the current selection, including slicer and cross-filter selections.

**Display formats** (approved 2026-12-09). Formatting never rounds the underlying value.

| Result | Display | Example |
|---|---|---|
| Monetary values and counts | Whole number with thousands separators | 22,199,966 |
| Percentages, including relative variance | One decimal place | 14.5% |
| Per-unit and per-order amounts (Average Selling Price, Gross Profit per Unit, Average Order Value) | Two decimals with thousands separators | 340.65 |
| Gross Margin % absolute variance | Percentage points, one decimal, `pp` suffix | +3.1 pp |
| Variances | Explicit + or −; zero has no sign | +8,989,492 |

No currency symbols or codes.

## 8. Comparability

**Policy: variance transparency** (stakeholder-approved 2026-12-09). It supersedes the earlier suppression requirements and the proposed query-time test of whether a value would change.

**Principles**
- Show every mathematically valid recorded variance. Comparability conditions add a contextual warning; they never blank or change CY, PY, Var or Var %.
- The only blanks are the mathematical safeguards in §7.
- Warnings are centralized in the shared semantic model and driven by configuration.
- Preserve every recorded transaction date. Do not correct the suspected 2011 reseller postings without verified source evidence.
- Resolve calendar causes first, using the alignment rules in §5.
- A warning states **potential** impact. It must not claim that a value is distorted when the evidence shows only that it may be.
- Show a warning only where it is relevant to the channel selection, metric, reporting period and effective date.

Evidence: [data-discovery.md](data-discovery.md) §11 and [validation.md](validation.md) §9.4.

| Warning | Applies when | Metrics |
|---|---|---|
| Reseller Daily and WTD | Period is Daily or WTD and Reseller is included (Reseller only, or combined) | All |
| Suspected displaced reseller postings | Reseller included, and a posting's recorded date and suspected attributable month fall on opposite sides of a CY or PY window boundary | Those flagged in the metric catalog: the six primary KPIs, Standard Product Cost, Active Resellers, Average Selling Price, Gross Profit per Unit, Average Order Value, and the reseller account and quota metrics except Sales Quota |
| Outside accepted historical coverage | A CY or PY window extends outside an included channel's accepted coverage | All |
| Partial-month reseller reporting | Reseller data in a partial month. Inactive: no current report page allows partial months (§4) | All |
| Internet order composition change (from 2012-12-28) | Internet included, CY window reaching the change and PY window ending before it | Orders, Units Sold, Active Customers, Average Selling Price, Gross Profit per Unit, Average Order Value and the five Customer Analytics flow metrics added in Step 28 (§9) |
| Reseller posting concentration | Reseller included | All |

- **Channel scope** is the effective channel selection, not the presence of transaction rows. No channel filter includes both channels. An Internet-only selection receives no reseller warnings.
- **Metric channel scope:** a channel's warning is shown only if that channel can also contribute to the metric. Active Consumers is Internet only, so it never receives reseller warnings; Active Resellers is Reseller only, so it never receives Internet warnings. Every other metric covers both channels. "Reseller included" in the table above means selected **and** within the metric's scope; likewise for Internet.
- **Displaced postings:** the suspected months are **qualified metadata**, not established source facts. The warning follows the window boundaries and the metric, not the other filters, so it can appear where a particular filtered value would be unchanged ([validation.md](validation.md) §9.4).
- **Historical coverage:** accepted analytical boundaries by channel (approved 2026-12-09), below. They are a reporting judgment, **not verified source completeness**.
- **Composition change:** warnings do not imply an operational cause, which is not established.
- **Status:** each comparison has one mathematical status: Not available (N/A), then Not meaningful (N/M), then Comparable. Warnings never change it.
- Rules, events, coverage boundaries and metric sensitivities are maintained centrally as configuration, never written into individual measures. Implementation: [architecture.md](architecture.md) §10.

### Accepted historical coverage

| Channel | Recorded transactions | Accepted coverage | Rationale |
|---|---|---|---|
| Internet | 2010-12-29 to 2014-01-28 | **2011-01-01 to 2013-12-31** | First full month; December 2013 has orders on all 31 days; January 2014 has no bike sales |
| Reseller | 2010-12-29 to 2013-11-29 | **2011-01-01 to 2013-11-30** | First full month; ends at the month-end of the last recorded posting |

No Executive Overview window at the current cutoff falls outside these boundaries. The coverage end is separate from the reporting cutoff, which they do not change.

### Windows potentially affected by displaced postings

These windows receive the warning. Only prior-year values are involved; no current-year window is. A trend point after the effective date, which shows prior-year context only, is tested on that displayed prior-year window.

| View | Potentially affected (reachable from selectable dates) |
|---|---|
| Fiscal YTD | As Of Dates 2012-12-31 to 2013-06-30 |
| R12M | As Of Dates 2013-02-28, 04-30, 06-30, 07-31 |
| Monthly trend points (PY) | February to August 2011 |
| Cumulative calendar YTD trend points (PY) | February, April, June and July 2011 |
| Cumulative fiscal YTD trend points (PY) | Every month, July 2011 to June 2012 |
| Daily, WTD, MTD, QTD, calendar YTD | None |

## 9. Customer metrics (approved 2026-12-11, Step 28)

Scope: **Internet consumers (B2C)**. Reseller accounts belong to the Reseller & Sales Force page. Page behavior: [specs/customer-analytics.md](specs/customer-analytics.md); SQL implementation: [architecture.md](architecture.md) §5.5. Implementation status: **complete (2026-12-12).** SQL foundation (Step 28.1, [validation.md](validation.md) §9.20), model measures (Step 28.2, §9.21) and report page (Steps 28.3–28.4) are built. Final validation against the original warehouse is in §9.25 (Step 28.5).

### Grain and classification

- **Customer:** a consumer, identified by the type-qualified Customer Key (§2).
- **Order:** a distinct sales order (one customer, one date [V]).
- **Order sequence:** a customer's orders ranked by order date, then order number. This makes same-day orders deterministic.
- **First observed purchase:** a customer's order with sequence 1, the earliest recorded order. This is **not confirmed acquisition**. Recorded history starts on 2010-12-29, and accepted coverage on 2011-01-01. A customer first observed early in coverage may have bought before it. `DimCustomer.DateFirstPurchase` equals the first observed order for every customer, but it comes from the same data, so it is not independent evidence. No evidence-start date is applied (decision 2026-12-11). The limitation is documented, not hidden.
- **No future leakage:** a classification as of date D uses only orders on or before D. Order-level attributes depend only on the customer's earlier orders. Point-in-time state comes only from the month-end snapshot.

### Flow metrics (Reporting Period windows, CY/PY, registered in `config.MetricCatalog`)

| Metric | Definition | Format, favorable direction |
|---|---|---|
| Active Consumers (existing, §2) | Distinct consumers with an Internet order in the window | `#,0`, Increase |
| New Customers | Distinct consumers whose first observed order falls in the window | `#,0`, Increase |
| Returning Customers | Distinct consumers with an order in the window and a first observed order before the window start | `#,0`, Increase |
| Returning Customer Share % | Returning Customers ÷ Active Consumers | `0.0%`, Neutral, variance in pp |
| Orders per Active Customer | Internet Orders ÷ Active Consumers | `#,0.00`, Neutral |
| Net Sales per Active Customer | Internet Net Sales ÷ Active Consumers | `#,0.00`, Neutral |

- **New + Returning = Active** in every filter context: each active customer's first observed order is either inside the window or before its start.
- **Window start** is the first date of the `Dim_Date` range in context: the CY or PY window under `Calc_Comparison`, otherwise the earliest date in the filter (a trend month, for example). The first observed date is a customer attribute held on every order (`Dim_Order[First Observed Order Date]`), so a customer is wholly New or wholly Returning within a window, including on days with several orders.
- All five are Internet scope, not displaced-posting affected, and composition sensitive. The Internet order composition change (§8) can affect them.
- Ratios are recalculated from aggregated values at every level. Orders per Active Customer and Net Sales per Active Customer count Consumer orders and sales only.
- Explicit `… CY` / `… PY` measures (Active Consumers, New Customers, Returning Customer Share %, Net Sales per Active Customer) exist for visuals that cannot carry a `Calc_Comparison` filter (the territory table). They equal the calculation items.
- Format: Returning Customer Share % uses `#,0.0%` in the model, the same convention as Gross Margin %; the catalog stores `0.0%`. Both display identically.
- Net Sales per Active Customer inherits the fixed-decimal (currency) type of Net Sales, so it is exact to 4 decimal places.
- **Returning Customers is 0, not blank, when consumers are active but none is returning** (Step 28.4a). It is blank only when Active Consumers is blank. Returning Customer Share % is then 0.0%. A PY of 0 gives Returning Customers the Comparison Status "Not meaningful" (Var % N/M); Returning Customer Share % stays Comparable (variance in pp).
- **Trend measures** `Active Consumers Trend CY`, `New Customers Trend CY` and `Returning Customers Trend CY` apply the `Current Year` trend item, so each month of the trailing 12 months is its own window. A month's New + Returning = Active.

### Point-in-time metrics (month-end snapshot; no CY/PY)

Evaluated at the effective As Of Date (a month-end) over every consumer **observed by that date**, i.e. with a first order on or before it.

| Item | Definition |
|---|---|
| Orders / Net Sales / Gross Profit To Date | Cumulative recorded values through the snapshot date. **Observed**, not predictive: not customer lifetime value |
| Days Since Last Order | Snapshot date − last order date on or before it |
| Recency band | 0–90, 91–180, 181–365, over 365 days since last order |
| Frequency band | 1, 2, 3+ orders to date (column `Frequency Band`, retained). The Recency by Frequency matrix uses the six purchase-frequency groups below |
| Inactive | No order for more than 365 days (configurable). **Descriptive only: inactivity is not churn.** Observed gaps between consecutive orders have a median of 272 days and a 90th percentile of 691 days |
| Value decile | 1 (highest) to 10, by Net Sales To Date over the **whole observed Internet population** at each snapshot date, calculated independently per date. Ties are broken by Customer Key. Territory and other filters select members; they never redefine membership |

Thresholds are maintained in `config.CustomerThreshold`, never in measures.

**Snapshot measures** (display folder Customer Snapshot): Customer Snapshot Date, Observed Customers, Inactive Customers, Inactive Customer Share %, Observed Net Sales to Date, Observed Gross Profit to Date, Observed Net Sales Share %, Observed Gross Profit Share %, Customer Snapshot Context.

- **One snapshot date.** `[Customer Snapshot Date]` is the Effective As Of Date when a snapshot exists for it (calendar month-ends 2011-01-31 to the cutoff), otherwise blank. Every snapshot measure filters to that single date and replaces any other snapshot-date filter, so values are never summed across months. A blank date blanks every snapshot measure; `[Customer Snapshot Context]` states why.
- **Independent of Reporting Period, Calendar Type and `Dim_Date`.** The snapshot has no relationship to `Dim_Date`, and the measures read only the As Of Date.
- **Protected from calculation items.** Snapshot measures are not in `config.MetricCatalog`, so every `Calc_Comparison` item passes them through unchanged.
- **Inactive Customers** returns a real 0 when customers are observed and none is inactive; it is blank only when the date is unsupported.
- **Customer Analytics presentation measures:** `Lifecycle Net Sales` and `Lifecycle Gross Profit` return exactly `[Observed Net Sales to Date]` and `[Observed Gross Profit to Date]`. They add only a dynamic format string for the lifecycle matrix: millions `#,0,,.00"M"` from 999,500, thousands `#,0,."K"` from 1,000, otherwise `#,0`. `Customer Mix Share %` is a cohort's share of its month's Active Consumers (`Customer Mix Month Total`).
- **Value shares** divide by the same measure without the decile, band and cohort filters. The 100% total is therefore the slicer selection (territory, customer). The Gross Profit share is by the **Net Sales** decile: there is no Gross Profit decile.

### Customer warnings (Step 28.2, `sql/config/82_add_customer_warnings.sql`)

All warn only and are Internet scope. Two child tables narrow a rule without changing the shared rule engine: `config.ComparisonRuleMetric` (the rule applies only to the listed metrics) and `config.ComparisonRuleCondition` (window conditions; all must hold). A rule without child rows is unrestricted, so every existing rule is unchanged.

| Rule | Applies when | Metrics | Evidence |
|---|---|---|---|
| `CUSTOMER_FIRST_OBSERVED` | Every window | New Customers, Returning Customers, Returning Customer Share % | Records start 2010-12-29; first observed purchase is not confirmed acquisition |
| `INTERNET_REPEAT_HISTORY` | The CY or PY window starts before 2012-12-28 | Returning Customers, Returning Customer Share % | First repeat Internet order 2012-12-28; none earlier ([data-discovery.md](data-discovery.md) §12) |
| `INTERNET_ACQUISITION_STEP` | CY reaches 2013-01-28 and PY ends before it | New Customers, Returning Customer Share %, Orders per Active Customer, Net Sales per Active Customer | Daily first observed customers 3–10 to 2013-01-27, then 41 on 2013-01-28 and about 38 a day afterwards |

The existing composition rule (§8) also applies, through the catalog flag, to the five flow metrics added in Step 28. It does not apply to Active Consumers, whose flag is undetermined ([validation.md](validation.md) §9.4). **Deployment dependency:** this configuration must be deployed together with the Step 28.2 model. A model without the rule-narrowing logic would show the three messages on every Internet metric.

### Shared purchase-frequency groups (Step 36.3.8, 2026-12-15)

`Param_PurchaseFrequency` (1, 2, 3, 4, 5, 6+ orders) is the one bucket standard for two visuals with **different time contexts**:

| Visual | Orders counted | Window | Follows |
|---|---|---|---|
| Customer Purchase Frequency | distinct orders per active consumer | the reporting window (`CY Window Start` to `CY Window End`) | Reporting Period, Calendar Type, Month Ending, Sales Territory |
| Recency by Frequency (matrix columns) | `Fact_CustomerSnapshot[Orders To Date]`: distinct orders on or before the snapshot date | the snapshot at Month Ending, cumulative | Month Ending, Sales Territory (not Reporting Period or Calendar Type) |

Identical boundaries are not identical windows: a customer can be in 1 order in the chart (one order in the window) and 3 orders in the matrix (three orders to date). Matrix cells: `Observed Customers`, `Observed Net Sales to Date` and `Observed Gross Profit to Date` count/sum snapshot customers whose Orders To Date lies in the group's Min Orders to Max Orders when a group is in context; with no group (totals) all observed consumers. The groups are exhaustive for observed consumers (at least one order), so group cells add to the row, column and grand totals. The 3+ groups of the old `Frequency Band` column equal the sum of the 3, 4, 5 and 6+ groups (validated).

### Recency by Frequency heatmap color standard (Step 36.3.9, 2026-12-15)

`Lifecycle Heatmap Color` colors the detail cells of the Recency by Frequency matrix with **one scale for the whole matrix**: the lowest populated detail cell of the selected metric (Customers, Net Sales or Gross Profit) is the lightest shade (#EEF4FC), the highest the darkest (#5B9BE0), linear in between; identical values get identical colors in any row or column. The minimum and maximum are found over the four recency rows by the purchase-frequency groups with the cell's own Recency, group and **group sort column** filters removed and every external filter kept (Month Ending, Sales Territory, other filters). Row totals, column totals, the grand total and blank cells are not colored and do not enter the scale; zero and negative values are colored. When all values are equal, or only one cell is populated, the darkest shade is used. Any visual that groups by a column and its sort column must remove both when it needs a scale across that axis.

### Customer Purchase Frequency (Step 36.3.7, 2026-12-15)

The Customer Analytics chart *Customer Purchase Frequency* shows the percentage of active customers in each purchase-frequency group.

- **Population:** active consumers in the reporting window (`CY Window Start` to `CY Window End`: Reporting Period, Month Ending and Calendar Type) and the page and slicer context (Internet scope, Sales Territory): customers with `Dim_Customer[Customer Type] = Consumer` and at least one sale in the window.
- **Frequency:** distinct orders (`Fact_Sales[Order Key]`, never order lines) of the customer in that window and context.
- **Groups** (`Param_PurchaseFrequency`, disconnected): 1, 2, 3, 4, 5 and 6+ orders, inclusive `Min Orders` to `Max Orders`. Mutually exclusive; every active customer is in exactly one. The profiled maximum is 19 orders; 6+ keeps the long tail to under 0.4% in the default window.
- **Numerator** `Purchase Frequency Customers`: customers in the group. **Denominator:** all active consumers in the same window and context (equals `Active Consumers CY`). `Purchase Frequency Share %` = numerator ÷ denominator; the six shares sum to 100%.
- **Tooltip:** `Purchase Frequency Net Sales` (the group's sales in the window) and `Purchase Frequency Net Sales per Customer` (that amount ÷ customers; not lifetime value).
- A group with no customers shows 0 while other groups have customers; with no active consumer every measure is blank. The windows follow the reporting period, so a daily or month-to-date window is dominated by single orders.
- **Tooltip window (Step 36.3.8):** `Purchase Frequency Window` shows the window's start and end dates and the Calendar selection in effect (diagnostic for the Fiscal and Calendar behaviour). Fiscal and Calendar differ only for YTD.
- The measures count orders with one grouped storage query (customer, distinct order count) and do not use the `Calc_Comparison` items; they are not in `config.MetricCatalog` and carry no comparability warning.

### Excluded (approved 2026-12-11)

Cohort retention curves and heatmaps (their pattern is a calendar artifact; see the limitations below), conventional RFM scoring, predictive customer lifetime value and churn prediction.

### Source limitations specific to customers

- **Returning behavior starts in late 2012.** No customer reorders before 2012. Customers acquired in 2011 and 2012 reorder only from December 2012 onwards (44 repeat orders in 2012, 5,305 in 2013). The first repeat order is dated 2012-12-28. Returning-customer prior-year values are therefore 0 (0.0% for the share) for every window ending before then. The Returning Customers variance % is N/M (Not meaningful), and the share variance is shown in pp.
- **Acquisition step on 2013-01-28** (previously described as "February 2013"). Daily first observed customers run at 3–10 until 2013-01-27, then 41 on 2013-01-28 and about 38 a day afterwards (December 2012 averaged 10.0 a day, January 2013 10.5, February 2013 38.8, March 2013 37.5). Monthly New customers rise from about 144–325 to about 1,050–1,160. The source doesn't explain this, and it follows the order composition change from 2012-12-28.
- **Frequency inflated in 2013.** All 35 customers with 11 or more orders were first observed in 2013, average about 47 per order, and reflect the composition change.
- **Unequal observation.** At the cutoff, first observed cohorts have between 0 and 1,065 days of history. Compare to-date values across cohorts only at equal tenure.

## 10. Reseller and sales force metrics (approved 2026-12-12, Step 29.2)

Scope: reseller accounts (B2B) and sales employees. Page behavior, measure design, quota guards and bridge precedence: [specs/reseller-sales-force.md](specs/reseller-sales-force.md). SQL foundation deployed (Step 29.2); measures built in the model (Step 29.3, below); page complete (2026-12-13).

| Term | Definition |
|---|---|
| Account | A reseller, identified by its type-qualified Customer Key (§2) |
| Active Accounts | Existing `Active Resellers` |
| New / Returning Accounts | First observed order inside / before the window, among active accounts. First observed is **not** confirmed acquisition |
| Reactivation | An order 7 or more calendar months after the account's previous order (more than 6 months). Measured between order months |
| Account Status (snapshot) | Months since the last order month: Current 0–3, Overdue 4–6, Lapsed 7–12, Inactive 13+. Descriptive; inactivity is not churn |
| Account Trend (snapshot) | Trailing 12 months vs the 12 before, first match: New (first observed within T12M), No activity, Lost activity (no positive T12M sales), Resumed (positive now, none before), Growing (> +10%), Declining (< −10%), Stable (±10% inclusive) |
| Value Tier (snapshot) | Accounts with positive T12M Net Sales ranked descending, ties by Customer Key; A while higher-ranked accounts hold under 50% of sales, B under 80%, else C. The account crossing a boundary takes the higher tier. Zero, negative or no sales: "No sales". Fixed per snapshot over all observed resellers; filters never change it |
| Credited representative | Employee recorded on the sale |
| Observed owner | Representative on the latest order on or before the snapshot date (highest order number on that date). **Inferred**, not an assignment |
| Quota Quarter | Source quota date mapped to the nearest quarter start (tolerance 7 days, otherwise the refresh fails). Source dates are retained |
| Sales Quota | Quota of complete quota quarters in the window |
| Quota-Eligible Sales | Net Sales of the employee-quarters that have that quota. Net Sales itself keeps all sales |
| Quota Attainment % / Variance | Quota-Eligible Sales ÷ or − Sales Quota. Blank without a complete quarter or under unsupported filters |

Band values and tolerances are configuration (`config.ResellerAccountThreshold`). Registered metrics (`config.MetricCatalog`, Reseller scope): New, Returning and Reactivated Accounts, Sales Quota, Quota-Eligible Sales, Quota Attainment %, Quota Variance. Warnings: first observed basis, and unconfirmed quota basis (`sql/config/85_add_reseller_warnings.sql`).

**Excluded:** quota allocation to product, territory or account; pro-rated partial quarters; declared `DimReseller.OrderFrequency` (contradicted by observed gaps); `DimEmployee` territory; churn prediction; commissions.

### 10.1 Model measures (Step 29.3)

Display folders: Quota, Accounts, Account Snapshot, Account Bridge, Presentation; helpers in Internal. Measures registered in `Config_MetricCatalog` (Sales Quota, Quota-Eligible Sales, Quota Attainment %, Quota Variance, New / Returning / Reactivated Accounts) take the `Calc_Comparison` items; all others pass through unchanged.

| Measure | Definition in the model |
|---|---|
| Active Accounts, Accounts Served | The existing `Active Resellers` (distinct Customer Key on order lines, so zero or negative lines count as activity). Under a representative it is accounts served by the credited representative; totals are recalculated distinct counts, never sums. No duplicate measure was created |
| Sales Quota | Quota rows of the quarters that are **complete in the date context**: every day of the quarter is in context and the quarter ends on or before the effective As Of Date. The `Dim_Date` relationship on Quota Quarter Start alone never makes a quarter eligible |
| Quota-Eligible Sales | For each quota row of those quarters, Net Sales of that employee inside that quarter (raw column sums, so a reapplied calculation item cannot change the quarter); 0 when quota exists and nothing was sold |
| Quota Attainment %, Quota Variance | Eligible ÷ Quota and Eligible − Quota, aggregated first |
| Comparable coverage | When the date context is the PY window and its complete quota quarters (in the same employee context) number differently from the CY window's, the four quota measures return blank **for PY only**: CY values stay, and Var, Var %, Var Display and Comparison Status show no comparison. Example: R12M to 2012-03-31 (4 quarters versus 1) |
| Filter guards | All quota measures are blank when `Dim_Product`, `Dim_SalesTerritory`, `Dim_Customer` (any reseller or business type) or `Dim_Order` is cross-filtered, when `Fact_Sales`, `Fact_ResellerSnapshot` or `Fact_CustomerSnapshot` is filtered directly, or when Reseller is not in the Sales Channel selection. `Dim_Employee`, `Dim_Date` and the parameter tables are supported. Visual selections (cross-highlighting) arrive as the same filters |
| Complete Quota Quarters, Quarters Meeting Quota | Always the CY window (explicit window, independent of calculation items). A quarter is met when the context's aggregate eligible sales reach its aggregate quota: per representative on a representative row, for the group on a group row |
| Quarterly Quota, Quarterly Quota-Eligible Sales | Quarter axis: full quota of each quarter whose days up to the As Of Date are all in context, including the quarter in progress, against sales to date. Attainment uses `Quota Attainment %`, which stays blank for the quarter in progress. `Quota Quarter Status`: "Complete" or "In progress: n of 3 months" |
| New / Returning Accounts | Active Resellers whose first observed order (any representative) is on or after / before the start of the context's date range; 0 instead of blank when accounts are active |
| Reactivated Accounts | Returning accounts whose first order in the context (lowest Order Sequence under the current filters) has `Is Reactivation Order` |
| Net Sales per Account (CY, PY) | Reseller Net Sales ÷ Active Resellers; explicit CY and PY versions apply the calculation item to numerator and denominator |
| Observed Accounts, At-Risk Accounts (and Year Earlier), Declining Accounts, Account Net Sales / Gross Profit / Gross Margin % T12M, T12M Share % | Single snapshot at the effective As Of Date (`Reseller Snapshot Date`, blank when no month-end snapshot exists). At-Risk = Overdue + Lapsed. Independent of Reporting Period, Calendar Type, `Dim_Date` and calculation items. `Dim_Employee` filters by observed owner |
| Sales Quota CY, Quota-Eligible Sales CY, Quota Attainment % CY, Quota Variance CY, Active Resellers CY (Step 29.4) | The base measure under the CY item, for visuals that cross-filter (no `Calc_Comparison` in the visual). Guards unchanged. Quota Variance CY is signed |
| Quota Quarter In Trailing Window (Step 29.4) | 1 for a quarter-axis point inside the 8 quarters ending with the quarter of the effective As Of Date; blank otherwise. Calendar and fiscal quarters share boundaries, so the window is the same for both calendar types; independent of Reporting Period |
| At-Risk Accounts Change (Step 29.4) | At-Risk Accounts − At-Risk Accounts Year Earlier; signed; an increase is unfavorable |
| Quota Coverage Label, Quota Attainment CY Color (Step 29.4) | One-line complete-quarter text (or the reason quota is blank) for the KPI; green when Quota Attainment % CY ≥ 100%, red below |
| Account Bridge Value, Account Bridge Accounts | `Param_AccountBridge` steps. Population and precedence as specs §5; value per class CY − PY, Prior Year step = PY Net Sales; with no step filter the value is CY Net Sales and the classes sum exactly to the Net Sales variance |

**Bridge under representative filters.** Classes are computed on the orders credited to the selected representatives: an account that moved to another representative is Lost Activity for the old one and Growing (or Reactivated) for the new one; it is never New, because New uses the account's first order with any representative. `Account Bridge Notes` counts both kinds of move in the context and states that Lost Activity is not churn. Territory and Business Type filters restrict the orders and accounts the same way.

**Data facts that limit the tests.** The source has no reseller order or line with zero or negative Net Sales and no quota row without sales in its quarter, so "activity without positive sales" and "quota without sales" exist only by construction. Both are handled (order presence, `+ 0`) and exercised by the in-progress quarter at As Of 2013-10-15, which has quota but no sales yet.

### 10.2 Quota Attainment % KPI card (Step 36.3.3)

The Reseller KPI card does not use `Calc_Comparison`: evaluating the base measures with their variance color exceeded the Power BI Service query memory limit. Six hidden measures, `Quota Attainment % Card …`, apply the same rules once per window.

| Card measure | Equals |
|---|---|
| Card CY, Card PY | `Quota Attainment %` under the CY and PY items, including the filter guards and the prior-year coverage rule |
| Card Variance, Card Variance Color | The Var Display item and `Quota Attainment % Variance Color` |
| Card CY Quarters, Card Variance Value | Helpers |

The base measures remain the reference and serve every other visual. **A change to the quota rules, the reporting windows or the favorable direction must be made in both implementations and checked with `dax/validation/run_quota_card_checks.ps1`.** The color measure hardcodes "increase is favorable".

### 10.3 KPI card comparison measures (Step 36.3.4)

The native KPI cards bind named measures where the old comparison table used `Calc_Comparison` columns. No metric definition, calculation item or favorable direction changed.

| Measure | Expression | Format |
|---|---|---|
| `<Metric> CY`, `<Metric> PY` | The base measure under the CY or PY item | Base measure's |
| `<Metric> Variance` (amounts, counts, per-unit) | The base measure under the `Var` item (numeric) | Signed: `+#,0;-#,0;#,0` or `+#,0.00;-#,0.00;#,0.00` |
| `Returning Customer Share % Variance` | The `Var Display` item (percentage points, text) | — |
| `<Metric> Variance %` | The `Var % Display` item (text, `N/A` or `N/M`) | — |
| `Net Sales Card Variance` | `Net Sales` under the `Var` item. `Net Sales Variance` stays text for the tables that use it | Signed whole number |
| `Gross Margin % Card Variance Color` | `Gross Margin % Variance Color` under the Variance item | — |

All are hidden, in `KPI Comparison\<Metric>` (55 measures with the six quota card measures). Gross Margin % cards use the existing `Gross Margin % Change` for the variance. Twelve `… Variance Color` measures also return their color when no comparison item filters them, as `Net Sales Variance Color` already did. `Account Value Tier Notes` (`Account Snapshot`) holds the tooltip text for the tier rules of §10; its 50% and 80% limits are written into the text and must be changed with `config.ResellerThreshold`. `Gross Margin % CY` now formats as `#,0.0%`, like the base measure.

Check: `dax/validation/run_kpi_card_checks.ps1` compares each card metric with the calculation-item results it replaced.

Step 36.3.5 adds one hidden tooltip measure, `Account Value Tier Name` (the tier in context, or "All value tiers"). `Account Value Tier Notes` now holds the classification text only.
