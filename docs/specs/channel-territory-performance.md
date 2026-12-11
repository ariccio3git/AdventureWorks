# Channel & Territory Performance: Page Specification

**Status:** **built, not yet functionally validated** (2026-12-11). Design approved 2026-12-11 with the refinements below. Not published.

Page behavior only. Metric and comparison rules are in [metrics.md](../metrics.md); shared presentation rules are in [report-design-standards.md](../report-design-standards.md).

## 1. Objective

**Primary question:** "Where do sales come from: which channel and which region, and how profitable is each?"

1. Channel mix and economics: Internet versus Reseller.
2. Territory ranking: which regions are growing or declining.
3. Actual profitability (standard-cost based, shown as recorded) kept distinct from data comparability limitations (warnings).

## 2. Slicers

The six global slicers, defaults, locked date filter and Reset Filters behavior are those of Executive Overview, **synchronized** across the pages. The trend KPI selector is **local** to this page.

## 3. KPI cards

Net Sales · Gross Profit · Gross Margin % · Orders · Active Customers · **Average Order Value** (new). Each shows the current value, prior value and variance, with a warning tooltip.

Average Order Value = Net Sales ÷ Orders, a ratio of aggregated amounts at every level. Orders are distinct order numbers, so the combined-channel value is total Net Sales over total distinct orders. Favorable direction is **Neutral** (a higher order value is not inherently better; it reflects order composition and channel mix), so its variance is shown in the neutral gray. It inherits the Orders warnings through the metric catalog (composition-sensitive, displaced-posting affected).

## 4. Visuals

| Visual | Position (x, y, w, h) | Content |
|---|---|---|
| Net Sales by Sales Channel | 24, 354, 340 × 294 | Clustered bar, CY and PY by channel. Cross-filters |
| Channel Economics | 376, 354, 624 × 294 | Rows are channels, with a total. Net Sales, Share, Var %, Gross Profit, Margin %, Orders, Avg Order. Does not cross-filter (uses a visual-level CY filter) |
| Trend by channel | 1012, 394, 564 × 254 | Current-period values by month, one line per channel (Internet navy, Reseller blue), for the KPI chosen in the local selector, always monthly (the Trend Type selector is not offered on this page: its CY vs PY options do not apply to a by-channel view). Prior-year lines are omitted to avoid four series; the CY vs PY trend is on Executive Overview and Product Performance. No effect on other visuals |
| Net Sales by Sales Territory | 24, 654, 720 × 278 | Group › Country › Region, collapsed to Group. Net Sales, Prior year, Var, Var %, Share, Gross Profit, Margin %. Totals on. Cross-filters |
| Net Sales by Region | 756, 654, 380 × 278 | Clustered bar, CY and PY by region, sorted by CY, labels on the CY bars only (PY is in the tooltip and the territory table) so all 10 regions fit without scrolling. Cross-filters |
| Net Sales Change by Region | 1148, 654, 428 × 278 | Diverging bar of up to 5 strictly positive and up to 5 strictly negative changes, at region grain, no drill. Cross-filters |

The Channel × Territory matrix is deferred.

## 5. Rules specific to this page

- **Sales Share %** is the share of current-period Net Sales within the channels and territories of the current selection. The 100% total ignores the visual's own channel and territory rows, so every hierarchy level, subtotal and the grand total share one denominator (the grand total shows 100%). Slicers and cross-filters define the total.
- **Territory gains and declines** use Net Sales Change, so the existing validity rule applies: a region is blank when its comparison period is not valid for the selected channels ([metrics.md](../metrics.md) §7). Strictly positive and strictly negative only; ties at fifth place are ordered by region name, so there are never more than five of each.
- **Profit coloring:** Gross Profit and Margin % values are red when the recorded profit is negative (an actual loss, independent of warnings). Variance colors follow each metric's favorable direction. Comparability warnings appear only in the status-line indicator and tooltips.
- **Average Order Value variance** is neutral gray by design.

## 6. Interactions

The channel bar, territory table, region bar and gains and declines chart **cross-filter** the other visuals and the KPI cards. Cards, the economics table and the trend have no effect on other visuals. The Reporting Period slicer does not filter the trend.

## 7. Limitations

- Profit is standard-cost based; currency is unconfirmed. Reseller margin is about 0% (negative in 2013), against about 41% for Internet; the page shows this as recorded.
- Territory is the key stored on each sales line (customer or reseller geography); the unused `NA` member is not shown.
- Reseller Daily and WTD periods are often blank; the Reseller warnings of [metrics.md](../metrics.md) §8 apply.
- Average Order Value above order level mostly reflects channel mix.
- With a single channel selected, channel visuals show one member.
