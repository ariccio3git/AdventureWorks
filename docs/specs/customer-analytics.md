# Customer Analytics: Page Specification

**Status:** **in progress, not complete.** Design approved 2026-12-11 (Step 28, with the modifications recorded in §9). The SQL foundation is deployed and validated (Step 28.1, [validation.md](../validation.md) §9.20). Semantic model, measures and the report page are not built. Not published.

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

Six cards, standard layout (CY value; PY, Var, Var % strip; warning tooltip):

Active Consumers · New Customers · Returning Customers · Returning Customer Share % (variance in pp) · Orders per Active Customer · Net Sales per Active Customer.

Definitions: [metrics.md](../metrics.md) §9. For windows starting before December 2012, prior-year Returning values are mostly zero, and their relative variance shows **N/M** by the standard rules.

## 4. Visuals

| Zone | Visual | Purpose | Basis |
|---|---|---|---|
| Middle left | Monthly active customers, stacked New vs Returning, trailing 12 months ending at the effective date | Shows acquisition volume and the rise of returning behavior | Flow (Fact_Sales + Dim_Order) |
| Middle right | Active customers by first observed year (stacked by cohort year, monthly) | Composition of the active base by cohort, without retention rates | Flow |
| Bottom left | Lifecycle matrix: Recency band × Frequency band; local selector for Customers, Net Sales To Date or Gross Profit To Date | Shows who is active, who has gone quiet, and how repeat buyers differ | Snapshot at the effective date |
| Bottom center | Value concentration: Net Sales To Date share by value decile (1–10), with Gross Profit To Date | Shows how concentrated observed value is (decile 1 holds 38.9% at the cutoff) | Snapshot |
| Bottom right | Territory table: Active Consumers, New Customers, Returning Customer Share %, Net Sales per Active Customer, with CY/PY/Var | Shows regional differences | Flow |

Positions follow the standard zones (§4 of the design standards). Exact geometry will be set during the build.

## 5. Rules specific to this page

- **Flow vs state:** KPI cards, the trends and the territory table follow the Reporting Period (CY/PY windows). Snapshot visuals show state **as of the Month Ending date** and have no CY/PY. Their subtitles say "as of <date>".
- **No future leakage:** snapshot measures select only `[Snapshot Date] = [Effective As Of Date]`. Flow classification uses order-level attributes that depend only on earlier orders.
- **Terminology:** "first observed purchase", never "acquired" or "acquisition date". "Observed Net Sales to date", never "lifetime value" or "CLV". "Inactive", never "churned" or "lost".
- **Value deciles** are fixed per snapshot date over the whole Internet population. A territory filter shows that territory's members of each decile, so the decile counts within a territory are not 10% each.

## 6. Interactions

- Trend and cohort visuals cross-filter the flow visuals (cards and territory table).
- Snapshot visuals respond to Month Ending and Sales Territory only. Date-axis clicks don't filter them: interactions are set to none.
- The territory table cross-filters every visual on the page.

## 7. Contextual warnings and limitations

Show these through the standard status line, KPI tooltips and visual subtitles:

1. **First observed purchase only:** history starts in December 2010, so a customer first observed early may have bought before.
2. **Returning behavior starts in late 2012:** earlier windows have almost no returning customers, which is a source characteristic.
3. **Acquisition step from February 2013 and the order composition change from 2012-12-28:** counts and per-customer ratios are not like-for-like across that boundary. The existing composition warning applies through the metric catalog.
4. **Unequal observation:** recent cohorts have little history. Compare to-date values only at equal tenure.
5. **Inactivity is not churn:** observed purchase gaps are long (median 272 days).

Items 1 and 2 need new configuration entries (`config.SourceDataEvent` or `config.ComparisonRule`). These were outside the Step 28.1 scope and need approval in Step 28.3.

## 8. Implementation sequence

| Step | Scope | Status |
|---|---|---|
| 28.1 | SQL foundation: `vw_Dim_Order`, `vw_Fact_CustomerSnapshot`, `config.CustomerThreshold`, metric catalog rows; validation | **Done** (2026-12-11) |
| 28.2 | Model: `Dim_Order` and `Fact_CustomerSnapshot` tables, relationships ([architecture.md](../architecture.md) §5.5), refresh | Pending |
| 28.3 | Measures (flow, snapshot, presentation), warning configuration; DAX reconciled to independent SQL on the original warehouse tables | Pending |
| 28.4 | Report page per §2–§7 | Pending |
| 28.5 | Functional acceptance in Desktop | Pending |

## 9. Design decisions (approved 2026-12-11)

- B2C scope. Retention curves, conventional RFM scoring, predictive CLV and churn prediction are excluded.
- The full historical month-end snapshot runs from January 2011 to November 2013.
- No arbitrary acquisition evidence start. Use first observed purchase terminology and document the coverage limitations.
- Recency bands (0–90, 91–180, 181–365, over 365 days), frequency bands (1, 2, 3+) and a configurable 365-day inactivity threshold. Inactivity does not imply churn.
- Observed Net Sales **and** Gross Profit are both included in customer value analysis.
- Fixed Internet-population value deciles, calculated independently at each snapshot date. Territory filters don't redefine membership.
- `Dim_Order` and `Fact_CustomerSnapshot` are approved.
- Product Category is removed and Sales Channel is fixed to Internet on this page.
