# Product Performance: Page Specification

**Status:** **complete** (2026-12-10). Requirements and design approved, implemented, and manual functional validation passed ([validation.md](../validation.md) §9.12–9.15). Published to the Power BI Service and to the web (Step 36, 2026-12-15; [validation.md](../validation.md) §9.53).

Page behavior only. Metric and comparison rules are in [metrics.md](../metrics.md); shared presentation rules are in [report-design-standards.md](../report-design-standards.md).

## 1. Objective

**Primary question:** "What are we selling, which products are driving growth, and how profitable are they?"

1. Sales, units and share of total by category, subcategory and product.
2. Change against the prior period, separating products sold in both periods, only the current one, or only the prior one.
3. Gross profit, margin and per-unit economics (standard-cost based), with loss-making products visible.

## 2. Slicers

The six global slicers, defaults, locked date filter and Reset Filters behavior are those of Executive Overview, **synchronized** between the two pages. The trend type and trend KPI selectors are **local** to this page.

## 3. KPI cards

Net Sales · Gross Profit · Gross Margin % · Units Sold · Average Selling Price · Gross Profit per Unit. Each is a native card with the current value, prior value and variance, with a warning tooltip ([design standards](../report-design-standards.md) §6).

## 4. Visuals

| Visual | Content |
|---|---|
| Product matrix | Category › Subcategory › Product, collapsed to Category. Net Sales, Share, Change, Var %, Gross Profit, Margin %, Margin change (pp), Status (product rows only). Sorted by Net Sales |
| Historical trend | Current vs Prior Year by month for the selected KPI (the six above) and trend type |
| Net Sales Change: Top 5 Gains and Declines | Diverging bar of the 5 largest increases and 5 largest decreases by Subcategory, green gains and red declines, sorted by change; drill down to Product ranks within the drilled subcategory |
| Product Sales vs Gross Margin % | Scatter: one point per product with current-period sales; X Net Sales, Y Gross Margin %, size Units Sold, color Category; dashed **zero-margin** line |
| Top 5 / Bottom 5 | Products by current-period **Gross Profit amount**, with Net Sales and Margin %. Products without current-period sales are excluded |

## 5. Rules specific to this page

- **Product grain:** product name, combining historical product versions. Size and color variants are separate products.
- **Net Sales Change** treats a period with no sales for a product as zero, only when the comparison period is valid ([metrics.md](../metrics.md) §7). Var and Var % keep the standard rules, so they show N/A where Change shows a value.
- **Product Status:** Current Period Only, Prior Period Only, Both Periods.
- **Share** is of the products in the current selection: all slicers and cross-filters apply to the total.

## 6. Interactions

Selections in the matrix, gains and declines chart, scatter and ranking tables **cross-filter** the other visuals and the KPI cards. Cards, the trend and text have no effect. The Reporting Period slicer does not filter the trend.

## 7. Limitations

- Profit is standard-cost based; currency is unconfirmed.
- Reseller sales are often below standard cost, so product profitability depends heavily on channel mix.
- Average Selling Price and Gross Profit per Unit above product level mostly reflect product mix.
- The Internet order composition change affects unit-based comparisons (warned).
- Over most prior-year comparisons, many products were sold in only one of the two periods.
- On Daily views where a channel recorded sales in only one of the two periods, Change and Status are blank.
- The gains and declines chart shows fewer than 10 bars when the selection has fewer than 5 increases or 5 decreases. Tied values at fifth place are all shown.

**Hierarchy header icons (Step 36.3.5):** the Product matrix and the gains and declines bar show the Drill up, Drill down, Next level and Expand icons; other header icons stay hidden. Both open at their top level (Category; Subcategory), and Reset Filters returns there (Step 36.3.6).

**Step 36.3.7 (2026-12-15):** *Top Product Sales Gains and Declines* has tightened title, subtitle and plot spacing so all ten bars (top 5, bottom 5) show without a scrollbar at the default level; subtitle "Which products are rising or falling?". Other subtitles follow [report-design-standards.md](../report-design-standards.md) §15; the Top 5 / Bottom 5 tables stay title-only.
