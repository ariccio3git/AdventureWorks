# Customer Analytics: Page Specification

**Status:** **complete (2026-12-12).** Design approved 2026-12-11 (Step 28, with the modifications recorded in §9). SQL foundation (Step 28.1, [validation.md](../validation.md) §9.20); semantic model, measures, field parameters and warning configuration (Step 28.2, §9.21); report page and refinements (Steps 28.3–28.4); final validation and completion (Step 28.5, §9.25). The page carries the corporate header since Step 31.2 ([report-design-standards.md](../report-design-standards.md) §4). Published to the Power BI Service and to the web (Step 36, 2026-12-15; [validation.md](../validation.md) §9.53).

This spec covers page behavior only. Metric definitions and classification rules are in [metrics.md](../metrics.md) §9. SQL objects and proposed relationships are in [architecture.md](../architecture.md) §5.5. Profiling evidence is in [data-discovery.md](../data-discovery.md) §12. Shared presentation rules are in [report-design-standards.md](../report-design-standards.md).

## 1. Objective

**Scope:** Internet customers (B2C, consumers). Reseller accounts and sales force performance belong to the next page, Reseller & Sales Force Analytics.

Primary questions:

1. How many customers are buying, and how many are new versus returning?
2. How often do customers come back, and how long between purchases?
3. Which customers have gone quiet: recency and frequency as of the reporting date?
4. How concentrated is observed customer value (Net Sales and Gross Profit to date)?
5. How is the active customer base composed by year of first observed purchase?

This page adds what the other three pages lack: the customer as the unit of analysis, with point-in-time state that never uses later transactions.

## 2. Slicers

| Slicer | Behavior on this page |
|---|---|
| Month Ending, Reporting Period, Calendar | Standard, synchronized, same defaults (`Latest` = approved cutoff 2013-11-30) and Reset behavior |
| Sales Territory | Standard, synchronized. It filters flow visuals by the order's territory and snapshot visuals by the customer's latest territory. It never changes value-decile membership |
| Sales Channel | **Not shown.** Fixed to Internet by a page-level filter. The slot shows the static label "Internet (consumers)" |
| Product Category | **Removed** (approved). Customer classification spans all products, and the snapshot has no product grain. Subtitles state "All product categories" |

The page must not join the `SalesChannel` or `ProductCategory` sync groups. A selection made on another page doesn't apply here, which the static label and subtitles make explicit. Confirm the sync behavior in Desktop during the build.

## 3. KPI cards

Six native cards (CY value; PY, Variance and, except the share, Variance % reference labels; warning tooltip; design standards §6):

Active Consumers · New Customers · Returning Customers · Returning Customer Share % (variance in pp) · Orders per Active Customer · Net Sales per Active Customer.

Definitions: [metrics.md](../metrics.md) §9. No repeat purchase is recorded before 2012-12-28, so prior-year Returning Customers and Returning Customer Share % are **0** (0.0%) for every window that ends before then, because consumers were active but none was returning (Step 28.4a; previously blank). Returning Customers variance % shows **N/M** (Comparison Status "Not meaningful"); the share variance is shown in pp.

Measures: `[Active Consumers]`, `[New Customers]`, `[Returning Customers]`, `[Returning Customer Share %]`, `[Orders per Active Customer]`, `[Net Sales per Active Customer]` through `Calc_Comparison`. The territory table uses the explicit `… CY` / `… PY` measures (Presentation folder). The page warning line uses `[Customer Comparability Indicator]` and `[Customer Comparability Notes]`.

## 4. Visuals

| Zone | Visual | Purpose | Basis |
|---|---|---|---|
| Middle left | Monthly active customers, stacked New vs Returning, trailing 12 months ending at the effective date | Shows acquisition volume and the rise of returning behavior | Flow (Fact_Sales + Dim_Order) |
| Middle right | Active customers by first observed year (stacked by cohort year, monthly) | Composition of the active base by cohort, without retention rates | Flow |
| Middle right | Lifecycle matrix: Recency band × purchase-frequency group (1, 2, 3, 4, 5, 6+ orders; Step 36.3.8); local selector `Param_CustomerLifecycleMetric` (Customers, Observed Net Sales to Date, Observed Gross Profit to Date) | Shows who is active, who has gone quiet, and how repeat buyers differ | Snapshot at the effective date |
| Bottom center | Value concentration by `Net Sales Value Decile` (1–10); local selector `Param_CustomerValueMetric` (Share of Observed Net Sales, Share of Observed Gross Profit) | Shows how concentrated observed value is (decile 1 holds 38.9% of Net Sales at the cutoff) | Snapshot |
| Bottom right | Territory table: Active Consumers, New Customers, Returning Customer Share %, Net Sales per Active Customer, with CY/PY/Var | Shows regional differences | Flow |

Positions follow the standard zones (§4 of the design standards). Exact geometry will be set during the build.

## 5. Rules specific to this page

- **Flow vs state:** KPI cards, the trends and the territory table follow the Reporting Period (CY/PY windows). Snapshot visuals show state **as of the Month Ending date** and have no CY/PY. Their subtitles say "as of <date>".
- **No future leakage:** snapshot measures select only `[Snapshot Date] = [Effective As Of Date]`. Flow classification uses order-level attributes that depend only on earlier orders.
- **Terminology:** "first observed purchase", never "acquired" or "acquisition date". "Observed Net Sales to date", never "lifetime value" or "CLV". "Inactive", never "churned" or "lost".
- **Value deciles** are fixed per snapshot date over the whole Internet population. A territory filter shows that territory's members of each decile, so the decile counts within a territory are not 10% each.
- **Deciles are ranked by Net Sales only.** SQL calculates one decile per customer and snapshot date, by Net Sales To Date. There is no Gross Profit decile. The Gross Profit option of the value selector therefore shows each **Net Sales** decile's share of observed Gross Profit. The axis title must say "Net Sales value decile" for both options.
- **Shares** are of the slicer selection (territory): the decile, band and cohort axes never define the 100% total.
- **Unsupported dates:** snapshot measures are blank unless the Month Ending date is a snapshot month-end (2011-01-31 to the cutoff). `[Customer Snapshot Context]` explains why ("No customer snapshot for …" or "Select one Month Ending date") and is the snapshot subtitle.

## 6. Interactions

- **As built (28.3):** the territory table cross-filters every visual. The monthly trend and the cohort chart send **no filter** to any visual: every point carries a month, and the CY/PY items replace `Dim_Date` filters, so a click could not change the window-based cards or table. The lifecycle matrix and the value chart cross-filter each other only; snapshot facts do not filter sales (the snapshot-to-customer relationship runs many-to-one), so their selections would not reach the flow visuals. Snapshot visuals respond to Month Ending and Sales Territory only. Cards, strips and status visuals send no filter.
- Snapshot visuals respond to Month Ending and Sales Territory only. Date-axis clicks don't filter them: interactions are set to none.
- The territory table cross-filters every visual on the page.

## 7. Contextual warnings and limitations

Show these through the standard status line, KPI tooltips and visual subtitles:

1. **First observed purchase only** (rule `CUSTOMER_FIRST_OBSERVED`): records start 2010-12-29, so a customer first observed early may have bought before. Every window; New, Returning, Returning Share.
2. **No repeat purchases before 2012-12-28** (rule `INTERNET_REPEAT_HISTORY`): when the CY or PY window starts before that date. Returning, Returning Share.
3. **Acquisition step on 2013-01-28** (rule `INTERNET_ACQUISITION_STEP`): recorded first purchases rose from about 10 to about 37 a day, cause not established. When CY reaches that date and PY ends before it. New, Returning Share, Orders and Net Sales per Active Customer. The existing order composition warning (from 2012-12-28) also applies to all six customer KPIs through the metric catalog.
4. **Unequal observation:** recent cohorts have little history. Compare to-date values only at equal tenure. (Subtitle text; not a rule.)
5. **Inactivity is not churn:** observed purchase gaps are long (median 272 days). (Subtitle text; not a rule.)

Rules 1–3 are in `config.ComparisonRule`, narrowed to the listed metrics by `config.ComparisonRuleMetric` and to the window conditions by `config.ComparisonRuleCondition` ([metrics.md](../metrics.md) §9). They warn only; no value is suppressed.

## 8. Implementation sequence

| Step | Scope | Status |
|---|---|---|
| 28.1 | SQL foundation: `vw_Dim_Order`, `vw_Fact_CustomerSnapshot`, `config.CustomerThreshold`, metric catalog rows; validation | **Done** (2026-12-11) |
| 28.2 | Model: `Dim_Order`, `Fact_CustomerSnapshot`, relationships ([architecture.md](../architecture.md) §5.5); flow, snapshot and presentation measures; field parameters; warning configuration (`82_add_customer_warnings.sql`); DAX reconciled to independent SQL on the original warehouse tables | **Done** (2026-12-11) |
| 28.3 | Report page per §2–§7 | **Done** (2026-12-11); page `d7146237af86ab514a99` |
| 28.4 | Functional acceptance in Desktop, refinements 28.4a–28.4g (§11–§17) | **Done** (2026-12-12); 28.4g manual check 7 of 7 passed; design approved and frozen |
| 28.5 | Final live validation against the original warehouse (§18) | **Done** (2026-12-12). **Customer Analytics is complete.** |

## 9. Design decisions (approved 2026-12-11)

- B2C scope. Retention curves, conventional RFM scoring, predictive CLV and churn prediction are excluded.
- The full historical month-end snapshot runs from January 2011 to November 2013.
- No arbitrary acquisition evidence start. Use first observed purchase terminology and document the coverage limitations.
- Recency bands (0–90, 91–180, 181–365, over 365 days), frequency bands (1, 2, 3+ in the `Frequency Band` column, retained; the Recency by Frequency matrix uses the six shared purchase-frequency groups from Step 36.3.8) and a configurable 365-day inactivity threshold. Inactivity does not imply churn.
- Observed Net Sales **and** Gross Profit are both included in customer value analysis.
- Fixed Internet-population value deciles, calculated independently at each snapshot date. Territory filters don't redefine membership. Confirmed in Step 28.2: deciles are ranked by Net Sales To Date only (no Gross Profit decile); the model column is `Net Sales Value Decile`.
- `Dim_Order` and `Fact_CustomerSnapshot` are approved.
- Product Category is removed and Sales Channel is fixed to Internet on this page.

## 10. As built (Step 28.3, 2026-12-11)

Page `Customer Analytics` (`d7146237af86ab514a99`), 1600 x 940, 4th visible page, after Channel & Territory Performance. Scope: page-level filter `Dim_SalesChannel[Sales Channel] = Internet`; the Sales Channel slot shows a static "Internet (consumers)" label; Sales Channel and Product Category slicers are omitted, so the page is in neither sync group. Global slicers: Month Ending (Latest), Reporting Period, Calendar, Sales Territory, each in the existing sync group.

| Zone | Visual |
|---|---|
| KPI row | Six cards (shape, card with CY, strip with PY, Variance, Variance %) with their own tooltip pages |
| Middle left | Stacked column, New vs Returning (`New Customers Trend CY`, `Returning Customers Trend CY`), trailing 12 months |
| Middle right | Stacked column, Active Consumers by First Observed Year (`Active Consumers Trend CY`), trailing 12 months |
| Middle right (Step 36.3.8) | Lifecycle matrix (Recency Band x purchase-frequency group), selector `Param_CustomerLifecycleMetric` (default Customers), subtitle `[Customer Snapshot Context]` |
| Bottom center | Value concentration by `Net Sales Value Decile` (axis titled "Net Sales value decile (1 = highest)"), selector `Param_CustomerValueMetric` (default Share of Observed Net Sales) |
| Bottom right | Territory table (Group > Country > Region): Active, New, Returning %, Net Sales per customer, each CY and PY |

Deviations from the approved design:
1. Territory table has CY and PY columns but **no Var / Var %**: no explicit variance measures exist, and variance by calculation item would need a `Calc_Comparison` field on a cross-filtering visual.
2. The cohort chart does not cross-filter (every segment click carries a month); spec section 6 had it filter the flow visuals.
3. Trailing 12 months comes from a hidden visual filter `Param_TrendType = Trailing 12 Months` on the trend and cohort charts.
4. Model additions (needed by the page): 12 presentation measures (`<KPI> Variance Color`, `<KPI> Tooltip Notes` for the six KPIs) and 3 explicit trend measures (`Active Consumers`, `New Customers`, `Returning Customers` `Trend CY` = `Current Year` item) so selectable charts carry no `Calc_Comparison` filter. No tables, columns or relationships changed.
5. The Month Ending / scope label uses a textbox with white fill and a #E1E5EB outline; its look against the slicers is to be judged in Desktop.

Reset bookmark `f6933235277a6d469a79`: targets the 4 global slicers, both local selectors, trend, cohort, matrix, value chart and territory table; data on, display and current page off; the locked `Executive Overview Selectable` filter is kept; the trend and cohort Trend Type filters are stored in `filters.byExpr`.

## 11. Step 28.4a fixes (2026-12-11)

Manual validation of 28.3 found three failures. Changes:

1. **Bottom-row layout.** The two heading textboxes are removed. Selectors sit in the title row of their chart (48 px, the dropdown minimum), above the chart in z order, right-aligned, clear of the title and subtitle. Matrix 24-404, value chart 416-776, territory table 788-1576, all y 654, height 278. The value chart title is "Value by Net Sales decile". Selector labels are shorter: Customers / Net Sales to date / Gross Profit to date; Share of Net Sales / Share of Gross Profit. The labels are the `Value1` strings of the two field-parameter tables; the saved defaults select the field references, so they are unchanged. **Territory table:** 788 px wide (was 708), short headers (Active, Active PY, New, New PY, Ret. %, Ret. % PY, Sales/Cust., Sales/Cust. PY) at 9 pt. Whether the horizontal scrollbar is gone is **not verifiable offline**.
2. **Returning PY.** `[Returning Customers]` returned BLANK when consumers were active but none was returning (PY windows start before 2012-12-28, when no repeat purchases are recorded), so the PY, Variance and Returning Share PY were blank. It now returns 0 when `[Active Consumers]` is not blank (blank only with no active consumers). PY is 0, Var is CY - 0, Var % stays blank (PY must be above zero), Returning Share PY is 0.0% and its variance is in percentage points. Comparability warnings still apply; nothing is suppressed.
3. **Snapshot isolation.** The Reporting Period and Calendar slicers now send **NoFilter** to the lifecycle matrix and the value chart. A static dependency scan (`dax/validation/check_snapshot_isolation.js`) shows the 9 snapshot measures and the helpers they use (Effective As Of Date, Approved Reporting Cutoff) do not reach Param_ReportingPeriod, Param_TrendType, Dim_Date, Calc_Comparison or Fact_Sales. The measures were already independent in the model, so the change you saw is **not reproduced offline**; if a snapshot value still moves with the Reporting Period, tell me which visual and value.

## 12. Step 28.4b refinements (2026-12-12)

Confirmed in manual revalidation and left unchanged: Returning PY and variance, Returning Share PY 0.0% (+39.5 pp), snapshot isolation, no horizontal scrollbar on the territory table, Reset, other pages. This section supersedes the labels and positions in sections 10 and 11.

- **Snapshot subtitle** (`[Customer Snapshot Context]`): "As of Nov 30, 2013" (abbreviated month). The messages for unsupported dates are unchanged.
- **Selector labels:** lifecycle = Customers, Net Sales, Gross Profit; value = Net Sales %, Gross Profit %. They are the `Value1` strings of the field-parameter tables; field references and saved defaults are unchanged.
- **Value chart:** title "Customer Value Concentration"; x-axis title "Customer groups by Net Sales (1 = highest)". The groups stay fixed by Net Sales to date when Gross Profit is shown.
- **Layout:** each of the matrix and the value chart has a dedicated selector row (y 654-702, 48 px) holding a "Show" label and a 200 px selector. The chart starts below it (y 702, height 230), so the selector no longer overlaps native title or subtitle text. Territory table unchanged (x 788, y 654, 788 x 278).
- **Value chart tooltip:** report-page tooltip `Tooltip Customer Value` (`c4268bba5411e648f885`, hidden, 380 x 248) showing the snapshot date and `[Customer Value Group Notes]`: group n of 10, who it contains in plain words, customers, share of Net Sales, share of Gross Profit, average Net Sales per customer, and a note that groups are fixed by Net Sales and a territory selection shows that territory's customers.

## 13. Step 28.4c refinements (2026-12-12)

Manual validation of 28.4b: 12 passed, 0 failed, 1 not tested. This section supersedes earlier geometry and titles.

- **Layout.** The "Show" textboxes and the selector row are removed. Each snapshot selector (140 px, 48 px high) is right-aligned over its visual's header area, at y 654, above the visual in z order; titles and subtitles are short enough to end left of it. Bottom row, y 654, height 278, 12 px gutters: matrix x 24 w 360; Customer Concentration x 396 w 400; territory table x 808 w 768, the same x and width as the cohort chart above it. The table lost 20 px of width (788 to 768); no horizontal scrolling is expected from its short headers, to be confirmed in Desktop.
- **Recency by Frequency heatmap.** `[Lifecycle Heatmap Color]` (Presentation) is the background of the matrix value cells, one formatting entry per lifecycle option so it follows the selector. A sequential blue from #EEF4FC (lowest cell) to #5B9BE0 (highest cell), scaled across the Recency x Frequency cells of the selected metric within the current Month Ending and territory selection (`ALLSELECTED`). Blank for totals and empty cells; font stays dark (#1F2937). Colour shows magnitude only.
- **Customer Concentration.** Title "Customer Concentration"; x-axis "Customer groups ranked by Net Sales". Groups stay the Net Sales deciles for both metrics. The tooltip page has a 42 px snapshot-date header and a 198 px notes body, to remove the vertical scrollbar.
- **Customer Mix by First Purchase Year.** Native 100% stacked column (`hundredPercentStackedColumnChart`), same fields, trailing 12 months (hidden Trend Type filter), theme colours, and no cross-filtering. Subtitle: "Share of active customers each month by year of first observed purchase". Tooltip: count (value), `[Customer Mix Share %]`, `[Customer Mix Month Total]`. No acquisition or retention claim.
- **Model additions:** `Lifecycle Selected Value` (hidden helper), `Lifecycle Heatmap Color`, `Customer Mix Share %`, `Customer Mix Month Total`. No table, column or relationship change.

## 14. Step 28.4d corrections (2026-12-12)

Desktop review of 28.4c: the selectors sat behind their visuals and the heatmap showed one colour.

- **Selector z-order.** The lifecycle and value selectors are now at z 95000 and 96000 (every data visual is at or below 91000; the navigator stays at 100000). Position (238 / 650, y 654, 140 x 48), interactions and defaults are unchanged.
- **Heatmap.** `[Lifecycle Heatmap Color]` found the lowest and highest cell with `ALLSELECTED` over the two band columns; in the matrix cell context that did not give the range of the cells, so every cell scaled against itself. It now builds the cells with `SUMMARIZE` over the two band columns inside `CALCULATETABLE`, removing the filters on the Recency and Frequency bands and their sort columns (the same pattern as the validated share measures) and keeping Month Ending, territory and the other cross-filters. Populated cells only, so blank cells are ignored; totals stay uncoloured. Endpoints #EEF4FC (lowest) and #5B9BE0 (highest). Expected at the default cutoff, Customers: 3,946 darkest, 106 lightest. **The cause is inferred, not observed: the corrected measure is checked live by `dax/validation/run_heatmap_checks.ps1` after Desktop reopens.**
- **Legend.** Ten native visuals under the matrix, inside its layout area: "Lower value", eight rectangles (#EEF4FC to #5B9BE0, same endpoints and linear steps as the measure), "Higher value". The matrix is 236 px high (y 654-890); the legend is at y 900-922, x 30-344. It states relative size only, not good or bad behaviour.

## 15. Step 28.4e matrix formatting (2026-12-12)

Manual validation of 28.4d: 14 passed, 1 failed (horizontal scrollbar in the matrix for Net Sales and Gross Profit).

- **Geometry.** Recency by Frequency x 24 w 380 (to 404); Customer Concentration x 416 w 380 (to 796); territory table unchanged (x 808 w 768); gutters 12 px. Selectors (140 px) are right-aligned inside each visual at x 258 and x 650, z 95000 / 96000. Legend widened to the matrix: "Lower value" x 30, eight 24 px steps x 102-294, "Higher value" x 300-376.
- **Matrix number formatting** (this visual only, per measure through `columnFormatting`): Customers whole numbers with separators; Net Sales and Gross Profit use automatic K/M display units with one decimal, right-aligned, also for totals. The project formats money without a currency symbol (`#,0`), so no symbol is added; the measure formats are unchanged. Header columns grow to fit.
- **Exact values.** The matrix has a report-page tooltip, `Tooltip Lifecycle Cell` (`835eb239bf5f73d91996`, hidden, 380 x 200): snapshot date and `[Lifecycle Cell Notes]` with the recency and frequency of the cell (or "All" for totals) and the uncompacted Customers, Net Sales to date and Gross Profit to date.
- **Contrast.** Cell font is a fixed near-black (#0B1220), about 6.4:1 on the darkest fill (#5B9BE0) and higher on lighter fills, so a dynamic font colour is not needed. Fills, endpoints and legend are unchanged; totals and blank cells stay unshaded.
- **Model:** one measure added, `Lifecycle Cell Notes`. No format string, table, column or relationship change.

## 16. Step 28.4f matrix display units (2026-12-12)

Desktop showed that the visual-level automatic display units of 28.4e did not apply: monetary cells showed full amounts with one decimal and the matrix scrolled horizontally. The cause is not confirmed (the precision setting took effect, the units did not). This section supersedes the monetary formatting in section 15.

- **New numeric measures** (Customer Snapshot folder): `[Lifecycle Net Sales]` = `[Observed Net Sales to Date]` and `[Lifecycle Gross Profit]` = `[Observed Gross Profit to Date]`, each with a dynamic format string: whole numbers below 1,000 (`#,0`), thousands as `714K` (`#,0,"K"`), millions as `2.03M` (`#,0.00,,"M"`), chosen per cell (and total) from its own value. No `FORMAT()`, no currency symbol, so values, sorting, totals and the heatmap stay numeric. The shared Observed measures keep `#,0`.
- **Lifecycle field parameter** options Net Sales and Gross Profit now reference the two new measures; Customers still references `[Observed Customers]` (whole numbers, `#,0`). The saved selector default (Customers) and the Reset bookmark are unchanged.
- **Matrix.** Heatmap fill, font colour and column formatting are bound to the new measure names; the visual-level display-unit and decimal settings are removed for the two monetary measures (alignment stays right). `[Lifecycle Heatmap Color]` and `[Lifecycle Selected Value]` choose the metric by the parameter order and the Observed measures, so they need no change.
- **Tooltip.** `Tooltip Lifecycle Cell` still shows exact, uncompacted values from the Observed measures.
- Geometry, selectors, legend and interactions are unchanged. Note: different cells in one column can show K and M together (for example 714K beside 2.03M).

## 17. Step 28.4g format string syntax (2026-12-12)

Desktop rendered the 28.4f millions format `#,0.00,,"M"` as `1,719,521.45,,M`: in Power BI custom formats (.NET-style) a scaling comma divides by 1,000 only when it sits **immediately left of the decimal point**; after the decimals it is literal. Corrected formats in `[Lifecycle Net Sales]` and `[Lifecycle Gross Profit]`: millions `#,0,,.00"M"`, thousands `#,0,."K"`, otherwise `#,0`. The millions branch starts at 999,500 so a value that rounds to 1,000K shows as 1.00M. The visual's Display units are explicitly None for both monetary measures (and None for Customers), so no extra scaling is applied. Values, totals, heatmap, tooltip and shared measures are unchanged.

## 18. Final validation and completion (Step 28.5, 2026-12-12)

Manual acceptance: 28.4g passed all 7 checks. The design is approved and frozen. Live validation used the Desktop model (28 tables, 133 measures, 8 relationships), as-of dates 2013-11-30 (cutoff) and 2013-06-30, and all territories and Australia. Results: [validation.md](../validation.md) §9.25. All material checks passed.

Final report behavior:

- **KPI cards and territory table:** CY vs PY through `Calc_Comparison` and the explicit `… CY` / `… PY` measures. Returning Customers is 0, not blank, when consumers are active but none is returning.
- **New and Returning Customers trend:** trailing 12 months to the Month Ending date. Each month: New + Returning = Active Consumers.
- **Customer Mix (100% stacked):** Active Consumers per month by first observed year. Cohorts sum to the month's Active Consumers and shares to 100% in every populated month.
- **Recency by Frequency matrix:** selector Customers / Net Sales / Gross Profit; heatmap over the visible cells (lightest #EEF4FC, darkest #5B9BE0); totals uncoloured. Net Sales and Gross Profit show K/M through dynamic format strings and equal the Observed measures exactly.
- **Customer Concentration:** the Net Sales value decile fixes group membership, also when Gross Profit % is selected. A territory selection shows that territory's customers in each group.
- **Tooltips:** `Customer Value Group Notes` and `Lifecycle Cell Notes` are populated for groups, cells, row and column totals and the grand total.
- **Snapshot visuals:** follow only Month Ending and territory/customer filters. Reporting Period and Calendar do not affect them.

Source limitations (unchanged; [metrics.md](../metrics.md) §9): first observed purchase is not confirmed acquisition (records start 2010-12-29); no repeat Internet purchases before 2012-12-28; acquisition step on 2013-01-28; 2013 frequency inflated by the order composition change; unequal observation across cohorts.

Deferred to final project cleanup: the three stale expectations in the DAX self-check scripts identified earlier. They do not affect the validated measures.

**Hierarchy header icons (Step 36.3.5):** the Customer Territory Performance matrix show the Drill up, Drill down, Next level and Expand icons; other header icons stay hidden. The matrix opens at Territory Group, and Reset Filters returns there (Step 36.3.6).

## 19. Step 36.3.7 refinements (2026-12-15)

- **Customer Purchase Frequency replaces Customer Mix by First Purchase Year** (middle right, same position and size; visual id kept). Native horizontal bar chart of the share of active consumers by number of distinct orders in the reporting window: 1, 2, 3, 4, 5 and 6+, ascending, percentage labels, tooltip with customers, Net Sales and Net Sales per customer. Subtitle: "How often do customers purchase?". It follows Reporting Period, Month Ending, Calendar Type and Sales Territory, receives the territory matrix cross-filter and sends no filter; internet-only by the page filter. Method and measures: [metrics.md](../metrics.md) §9. Primary question 5 (§1) becomes "How often do customers purchase?". The Customer Mix measures (`Customer Mix Share %`, `Customer Mix Month Total`, `Active Consumers Trend CY`) remain in the model, unused by any visual.
- **Subtitles** are business questions ([report-design-standards.md](../report-design-standards.md) §15). The snapshot as-of date is the Month Ending slicer value; the subtitles of Customer Concentration and Recency by Frequency show the question, or the snapshot-context message when no snapshot exists.
- Default distribution (fiscal YTD, all territories): 92.5%, 6.5%, 0.6%, 0.1%, 0.0%, 0.4% of 8,961 active consumers ([validation.md](../validation.md) §9.50).

## 20. Step 36.3.8 final formatting and Calendar filter correction (2026-12-15)

Step 36.3.7 Service validation: **23 passed, 0 failed, 0 untested**, with additional formatting observations and one reported defect (the Calendar slicer did not appear to filter Customer Purchase Frequency in the Service). Service acceptance of this step is pending.

- **Placement swap.** Recency by Frequency now occupies the large middle-right slot (x 808, y 354, 768 x 294, z 36000); Customer Purchase Frequency the small bottom-left slot (x 24, y 654, 380 x 278, z 89000; 380 is less than half of the previous 768). The lifecycle selector moved to x 1430, y 354 (140 x 48, right-aligned inside the matrix, 6 px margin); the legend ("Lower value", eight swatches, "Higher value") moved with the matrix and sits inside its card at y 612-634 (x 814-1160). Titles, subtitles, selectors, styling and margins are unchanged; gutters stay 12 px.
- **Shared frequency groups.** Both visuals use `Param_PurchaseFrequency`: 1, 2, 3, 4, 5, 6+ orders (six groups). The small slot fits all six bars without scrolling (about 44 px per category, 29 px bars), so the preferred six-group set was kept and no reduction to five or four was needed. The matrix columns are these groups. The time contexts stay different: the chart counts distinct orders per active customer **within the reporting period**; the matrix counts the orders a customer has placed **to date** at the Month Ending snapshot (`Fact_CustomerSnapshot[Orders To Date]`). Identical boundaries are not identical windows. The matrix does not follow Reporting Period or Calendar Type.
- **No SQL or refresh needed.** `Orders To Date` is already in the imported snapshot, so the matrix groups are a measure-level filter on that column. The old `Frequency Band` columns (1, 2, 3+) stay in the model, unused by this matrix.
- **Matrix measures.** `Observed Customers`, `Observed Net Sales to Date` and `Observed Gross Profit to Date` apply the group's Min/Max Orders to `Orders To Date` when a group is in context (no group in context: unchanged). `Lifecycle Heatmap Color` scales over the Recency x group cells; `Lifecycle Cell Notes` reports the group.
- **Numbers.** `Lifecycle Net Sales` and `Lifecycle Gross Profit` no longer abbreviate (the K/M dynamic format was removed): whole numbers with thousands separators for customers, Net Sales and Gross Profit, in cells and totals. Headers are right-aligned over their columns; row padding 4. No scrollbar at 768 px.
- **Customer Purchase Frequency formatting.** Share % as the primary metric, % labels, navy bars, ascending order, tooltip, subtitle all unchanged. The value axis end is 1.22 (was 1.1) so a 100% label fits beside its bar in the narrower slot. The tooltip gained "Reporting window" (`Purchase Frequency Window`: start to end dates and the Calendar selection in effect).
- **Calendar defect.** Investigation found no missing interaction (the Calendar slicer has no `visualInteractions` entry for the chart, so it filters it) and no calculation fault (the measures read `CY Window Start/End`, which follow `Selected Calendar Type`). In Desktop the chart changes with the Calendar slicer: fiscal YTD 92.5% / 6.5% / 0.6% / 0.1% / 0.0% / 0.4% of 8,961, calendar YTD 85.9% / 11.6% / 1.7% / 0.4% / 0.1% / 0.2% of 15,834. Calendar and Fiscal differ **only for the YTD period**; for Daily, WTD, MTD, QTD and R12M both give the same window, so no change is expected. The defect could not be reproduced locally; see [validation.md](../validation.md) §9.51 for the reconciliation, the tooltip diagnostic and what to check in the Service.
- **Sales Channel textbox** corner radius 2 -> 6 (the slicers' radius, from the theme). Text, size, colors and typography unchanged.
- **Bar thickness.** Reference: Executive Overview *Net Sales by Product Category* (4 categories, 21 px rendered bars). Net Sales by Channel (Executive Overview) now has `innerPadding` 54 (was 12) and the Channel & Territory page chart 59 (was 12), rendering 21 px bars. The padding differs because the category band differs; the rendered thickness is what is matched. Bar lengths, labels, colors, order, tooltips and interactions are unchanged.

## 21. Step 36.3.9 matrix-wide heatmap (2026-12-15)

Step 36.3.8 Service validation: **14 passed, 1 failed, 0 not tested** (the failure was the heatmap). The Recency by Frequency heatmap now uses one color scale for the whole matrix instead of one scale per frequency column; cause, change and validation in [validation.md](../validation.md) §9.52 and the standard in [metrics.md](../metrics.md). Only the DAX of `Lifecycle Heatmap Color` changed (the group table is cleared as a whole, including its sort column); matrix values, totals, layout, frequency groups, number formats, selector and legend are unchanged.
