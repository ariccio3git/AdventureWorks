# Channel & Territory Performance: Page Specification

**Status:** **complete** (2026-12-11). Requirements and design approved, implemented, and manual functional validation passed ([validation.md](../validation.md) §9.16–9.19). Published to the Power BI Service and to the web (Step 36, 2026-12-15; [validation.md](../validation.md) §9.53).

Page behavior only. Metric and comparison rules are in [metrics.md](../metrics.md); shared presentation rules are in [report-design-standards.md](../report-design-standards.md).

## 1. Objective

**Primary question:** "Where do sales come from: which channel and which region, and how profitable is each?"

1. Channel mix and economics: Internet versus Reseller.
2. Territory ranking: which regions are growing or declining.
3. Actual profitability (standard-cost based, shown as recorded) kept distinct from data comparability limitations (warnings).

## 2. Slicers

The six global slicers, defaults, locked date filter and Reset Filters behavior are those of Executive Overview, **synchronized** across the pages. The trend KPI selector is **local** to this page.

## 3. KPI cards

Net Sales · Gross Profit · Gross Margin % · Orders · Active Customers · **Average Order Value** (new). Each is a native card with the current value, prior value and variance, with a warning tooltip ([design standards](../report-design-standards.md) §6).

Average Order Value = Net Sales ÷ Orders, a ratio of aggregated amounts at every level. Orders are distinct order numbers, so the combined-channel value is total Net Sales over total distinct orders. Favorable direction is **Neutral** (a higher order value is not inherently better; it reflects order composition and channel mix), so its variance is shown in the neutral gray. It inherits the Orders warnings through the metric catalog (composition-sensitive, displaced-posting affected).

## 4. Visuals

| Visual | Position (x, y, w, h) | Content |
|---|---|---|
| Net Sales by Channel (subtitle: current vs prior year; label shows Variance %) | 24, 354, 340 × 294 | Clustered bar, CY and PY by channel. The CY bar is labeled with its signed Variance %; the PY bar has no label. Report-page tooltip `Tooltip Channel Sales`. Cross-filters |
| Channel Performance (was Channel Economics; subtitle: profit at standard cost) | 376, 354, 624 × 294 | Rows are channels, with a total. Net Sales, Share, Var %, Gross Profit, Margin %, Orders, Avg Order. Does not cross-filter. Uses explicit CY measures (no `Calc_Comparison` filter), including `Orders CY` and `Average Order Value CY` |
| Historical trend | 1012, 394, 564 × 254 (KPI selector 1368, 346, 208 × 48, right-aligned with the chart) | Single native line chart, one navy line for the **combined selected channels** (responds to the channel slicer and cross-filters; no Legend or Small multiples field), for the KPI chosen in the local selector, monthly, current period. Non-additive KPIs are calculated on the combined filter context. Dynamic title and subtitle say "selected channels". Prior-year lines are omitted; the CY vs PY trend is on Executive Overview and Product Performance. The earlier small-multiples design is kept as a pattern in [report-design-standards.md](../report-design-standards.md) |
| Net Sales by Sales Territory | 24, 654, 720 × 278 | Group › Country › Region, collapsed to Group. Net Sales, Prior year, Var, Var %, Share, Gross Profit, Margin %. Totals on. Cross-filters |
| Net Sales by Region | 756, 654, 380 × 278 | Clustered bar, CY and PY by region, sorted by CY, same labeling as the channel bar (CY bar labeled with Variance %, PY bar unlabeled) and report-page tooltip `Tooltip Region Sales`; minimum category height lowered so all 10 regions fit without scrolling. Cross-filters |
| Net Sales Change by Region | 1148, 654, 428 × 278 | Diverging bar of up to 5 strictly positive and up to 5 strictly negative changes, at region grain, no drill. Cross-filters |

The Channel × Territory matrix is deferred.

## 5. Rules specific to this page

- **Sales Share %** is the share of current-period Net Sales within the channels and territories of the current selection. The 100% total ignores the visual's own channel and territory rows, so every hierarchy level, subtotal and the grand total share one denominator (the grand total shows 100%). Slicers and cross-filters define the total.
- **Territory gains and declines** use Net Sales Change, so the existing validity rule applies: a region is blank when its comparison period is not valid for the selected channels ([metrics.md](../metrics.md) §7). Strictly positive and strictly negative only; ties at fifth place are ordered by region name, so there are never more than five of each.
- **Profit coloring:** Gross Profit and Margin % values are red when the recorded profit is negative (an actual loss, independent of warnings). Variance colors follow each metric's favorable direction. Comparability warnings appear only in the status-line indicator and tooltips.
- **Average Order Value variance** is neutral gray by design.

- **Bar labels and tooltips:** the label measure `Net Sales CY Variance Label` returns Net Sales CY (so bar lengths are the actual CY values); its dynamic format string displays the `Net Sales Variance %` text, including N/A and N/M. It is for these two charts only. The default tooltip would repeat the hovered bar's own value, so both charts use a report-page tooltip (region or channel, then CY, PY, Variance and Var % once, for either bar).
- **Independent trend scales:** the by-channel panels deliberately do not share a Y axis, because Average Order Value differs about twenty-fold between channels. Compare levels with the channel bar or the table, not by panel height.

## 6. Interactions

The channel bar, territory table, region bar and gains and declines chart **cross-filter** the other visuals and the KPI cards. Cards, the economics table and the trend have no effect on other visuals. The Reporting Period slicer does not filter the trend.

## 7. Limitations

- Profit is standard-cost based; currency is unconfirmed. Reseller margin is about 0% (negative in 2013), against about 41% for Internet; the page shows this as recorded.
- Territory is the key stored on each sales line (customer or reseller geography); the unused `NA` member is not shown.
- Reseller Daily and WTD periods are often blank; the Reseller warnings of [metrics.md](../metrics.md) §8 apply.
- Average Order Value above order level mostly reflects channel mix.
- With a single channel selected, channel visuals show one member.

## Step 26.3 notes

- Titles: Net Sales by Channel · Channel Performance · Sales Territory Performance · Net Sales by Region · Top Regional Sales Gains and Declines · dynamic `Monthly [KPI] Trend, FY…` (`Channel Trend Title`). Each carries a one-line subtitle.
- Month Ending shows `Latest` for the approved cutoff.

## Step 26.1 notes

- Month Ending slicer: strict single-select, saved selection 2013-11-30, stored in the Reset Filters bookmark.
- Bottom-row visuals (y >= 654) were raised above all other visuals on the three visible pages so hierarchy expand/collapse icons are not obscured; positions and sizes unchanged.

**Hierarchy header icons (Step 36.3.5):** the Sales Territory Performance matrix show the Drill up, Drill down, Next level and Expand icons; other header icons stay hidden. The matrix opens at Territory Group, and Reset Filters returns there (Step 36.3.6).

## Step 36.3.7 notes (2026-12-15)

- *Top Regional Sales Gains and Declines* is now **Regional Sales Gains and Declines**: every region in the selection (ten at the default), sorted by Net Sales change descending, green gain and red decline, tooltips Net Sales CY and PY, subtitle "Where are sales rising or falling?". No top N. It uses `Territory Net Sales Change` ([metrics.md](../metrics.md) §7); the changes add up to the KPI variance.
- *Net Sales by Channel* and *Net Sales by Region*: variance label at the end of the CY bar as on Executive Overview; thicker bars. *Net Sales by Region* shows a scrollbar for the tenth region (ten regions × two bars exceed the plot height of a 278 px row).
- Subtitles are business questions ([report-design-standards.md](../report-design-standards.md) §15).
