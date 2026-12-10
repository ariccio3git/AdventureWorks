# Product Performance: Page Specification

**Status:** requirements and design approved (2026-12-10). Implemented; model logic validated, rendering checked by screenshot, manual interaction testing pending ([validation.md](../validation.md) §9.12).

Page behavior only. Metric and comparison rules are in [metrics.md](../metrics.md); shared presentation rules are in [report-design-standards.md](../report-design-standards.md).

## 1. Objective

**Primary question:** "What are we selling, which products are driving growth, and how profitable are they?"

1. Sales, units and share of total by category, subcategory and product.
2. Change against the prior period, separating products sold in both periods, only the current one, or only the prior one.
3. Gross profit, margin and per-unit economics (standard-cost based), with loss-making products visible.

## 2. Slicers

The six global slicers, defaults, locked date filter and Reset Filters behavior are those of Executive Overview, **synchronized** between the two pages. The trend type and trend KPI selectors are **local** to this page.

## 3. KPI cards

Net Sales · Gross Profit · Gross Margin % · Units Sold · Average Selling Price · Gross Profit per Unit. Each shows the current value, prior value and variance, with a warning tooltip.

## 4. Visuals

| Visual | Content |
|---|---|
| Product matrix | Category › Subcategory › Product, collapsed to Category. Net Sales, Share, Change, Var %, Gross Profit, Margin %, Margin change (pp), Status (product rows only). Sorted by Net Sales |
| Historical trend | Current vs Prior Year by month for the selected KPI (the six above) and trend type |
| Net Sales Change by Subcategory | Bar, sorted by change, green gains and red losses; drill down to Product |
| Product Sales vs Gross Margin % | Scatter: one point per product with current-period sales; X Net Sales, Y Gross Margin %, size Units Sold, color Category; dashed **zero-margin** line |
| Top 5 / Bottom 5 | Products by current-period **Gross Profit amount**, with Net Sales and Margin %. Products without current-period sales are excluded |

## 5. Rules specific to this page

- **Product grain:** product name, combining historical product versions. Size and color variants are separate products.
- **Net Sales Change** treats a period with no sales for a product as zero, only when the comparison period is valid ([metrics.md](../metrics.md) §7). Var and Var % keep the standard rules, so they show N/A where Change shows a value.
- **Product Status:** Current Period Only, Prior Period Only, Both Periods.
- **Share** is of the products in the current selection: all slicers and cross-filters apply to the total.

## 6. Interactions

Selections in the matrix, subcategory chart, scatter and ranking tables **cross-filter** the other visuals and the KPI cards. Cards, the trend and text have no effect. The Reporting Period slicer does not filter the trend.

## 7. Limitations

- Profit is standard-cost based; currency is unconfirmed.
- Reseller sales are often below standard cost, so product profitability depends heavily on channel mix.
- Average Selling Price and Gross Profit per Unit above product level mostly reflect product mix.
- The Internet order composition change affects unit-based comparisons (warned).
- Over most prior-year comparisons, many products were sold in only one of the two periods.
- On Daily views where a channel recorded sales in only one of the two periods, Change and Status are blank.
- The subcategory chart scrolls; the largest declines are at the bottom.
