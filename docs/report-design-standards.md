# Report Design Standards

Reusable presentation rules for every page of the AdventureWorks Power BI report. The reference implementation is the **Executive Overview** page. Values below were read from its PBIR definition (2026-12-10).

Business rules are not repeated here: metrics, periods, variance and warnings are in [metrics.md](metrics.md); page behavior is in `docs/specs/`; model design is in [architecture.md](architecture.md).

## 1. Report structure

One multi-page report on the shared `AdventureWorks Sales` semantic model (approved 2026-12-10; replaces the earlier plan for separate thin reports).

| Order | Visible page | Status |
|---|---|---|
| 1 | Executive Overview | Complete |
| 2 | Product Performance | Complete |
| 3 | Channel & Territory Performance | Complete |
| 4 | Customer Analytics | Complete (2026-12-12) |
| 5 | Reseller & Sales Force Analytics | Complete (2026-12-13) |
| Hidden | About | Complete (2026-12-13, Step 33). Informational page, last in page order, not in the navigator; opened from the header information button (§4) |

Approved roadmap 2026-12-11, revised 2026-12-13. **Order & Fulfillment Analytics is deferred** and has no page: due and ship dates are fixed offsets of the order date and freight is a fixed share of sales, so the source lacks meaningful operational variation ([data-discovery.md](data-discovery.md) §14). **Corporate Branding & Visual Consistency is complete** (Step 31, 2026-12-13) across the five pages: corporate identity and header (Step 31.2, [validation.md](validation.md) §9.31); report-wide visual consistency (Step 31.3: smoothed trends, colors on totals, tooltip alignment, §9.32); final visual validation, 10 of 10 checks passed, and portfolio screenshots (Step 31.4, §9.33). The standalone Internet Sales Performance and Reseller Sales Performance pages were eliminated because they overlapped the existing pages. **About Page & Portfolio Authorship is complete** (Step 33, 2026-12-13; [specs/about.md](specs/about.md), [validation.md](validation.md) §9.39).

### Portfolio screenshots

One PNG per visible page in `assets/screenshots/` (`executive-overview`, `product-performance`, `channel-territory-performance`, `customer-analytics`, `reseller-sales-force-analytics`), plus `about` for the hidden About page, used by the README. Hidden tooltip pages are not captured.

- **State:** default view after Reset Filters: Month Ending *Latest*, YTD, Fiscal, approved default slicers; the page's own tab selected in the navigator (About: no tab selected); no visual selected, no hover icons or tooltips.
- **Content:** canvas only: no Desktop chrome, gray margins or Filters pane; the complete header and every visual visible. Limited cropping is permitted to remove Desktop pixels outside the canvas, identical for every captured page, and never removing report content.
- **Accepted exception (2026-12-14):** the thin navy outline around the header is part of the canvas capture and is kept.
- **Size:** the 1600 × 940 aspect ratio (80:47) at 1600 × 940 or a higher native resolution, the same for every captured page; lossless PNG; never upscaled, resized, resampled, distorted or retouched. The current set (2026-12-15, Step 36.6.1) is six 2326 × 1366 native canvas renders with no crop of report content ([validation.md](validation.md) §9.54); it supersedes the 2026-12-14 set, which predated the final report.
- **Method (current set, Step 36.6.1):** automated capture from a **scratch copy** of the project, so the real project and its data cache are never opened. `powerbi-report-author preview --host desktop --screenshot --page <id> --scale 1` with the Desktop window restored (not maximized) and set to 1612 × 975 (window coordinates), which renders the canvas at exactly 2326 × 1366 in a 2392 × 1600 capture; the canvas rectangle (x 0, y 117, 2326 × 1366) is cropped losslessly and its edges are checked against the surround. No refresh, no save; the copy is closed with no unsaved changes. Window sizes depend on the display scaling of the capture machine and must be re-derived on another.
- **Earlier sets:** two methods produced the 2026-12-14 set.
  - *Five analytical page images:* manual capture of the Desktop canvas (Snipping Tool) after closing and reopening Desktop without saving ([validation.md](validation.md) §9.40).
  - *`about.png` (final, Step 35.3):* automated native-resolution capture. `powerbi-report-author preview --screenshot` at scale 1, with the Desktop window temporarily widened so the canvas rendered at exactly 2326 × 1366; that rectangle was extracted losslessly from the window capture and the window restored (§9.43).
  - The automated command records the whole window, including margins, the Filters strip and the current interaction state, and its page size follows the window (§9.33). Use it only with the canvas sized natively and the canvas rectangle extracted and reviewed.
- Do not save Desktop after a capture session; verify the definitions against a pre-capture hash baseline.

Tooltip pages and the About page are hidden. Every analytical page, and About, has the corporate header (§4): the AdventureWorks logo and wordmark on the left and a native **page navigator** to their right (272, 8, 1264 × 32; current page filled primary). The navigator lists visible pages automatically and explicitly excludes hidden and tooltip pages. The five analytical pages also have an **About** information button at the far right of the header.

## 2. Theme

Source: [adventureworks-executive.json](../assets/themes/adventureworks-executive.json), registered in the report. Set styling in the theme where possible; override per visual only where this document says so.

| Use | Color |
|---|---|
| Primary: current year, titles, KPI values | `#0B2E59` |
| Prior year | `#A6ADB7` |
| Accent: buttons, table accent | `#1F6FD1` |
| Body text | `#1F2937` |
| Secondary text, neutral variance | `#5B6573` |
| Favorable | `#1E7B45` |
| Unfavorable | `#C0392B` |
| Warning text | `#92500A` |
| Page background | `#F4F6F9` |
| Visual background / border | `#FFFFFF` / `#E1E5EB`, radius 6 |

Defaults: no drop shadow, visual headers hidden, 8 px padding.

**Hierarchy visuals are the exception** (Step 36.3.5). The theme hides every visual header, which also hides the drill icons. The five visuals with a drillable axis (Product matrix, Product gains and declines bar, Sales Territory matrix, Customer Territory matrix, Sales Representative Scorecard) override it to show Drill up, Drill down, Next level and Expand only. Add the same override to any new hierarchy visual.

**Hierarchy default level** (Step 36.3.6). Every visual with a drillable hierarchy opens at its top level (Category, Subcategory for the gains and declines bar, Sales Territory Group, Sales Group), and Reset Filters returns it there. Readers drill and expand from that level.

- Visual definition: only the top-level projection has `active: true`, and there is no `expansionStates`.
- Reset bookmark: the visual is a target, and `singleVisual.activeProjections` lists the top-level field only, with no `expansionStates`.
- A Desktop save after drilling or expanding stores that state; check both places before committing.

Branding uses existing theme colors only; the theme was not changed for it:

| Branding use | Color |
|---|---|
| Logo main mountain, wordmark, selected navigator tab, navigator text | `#0B2E59` (primary) |
| Logo secondary mountain accent | `#1F6FD1` (accent) |
| Header band | `#FFFFFF` |
| Inactive navigator tab / hover | `#F4F6F9` / `#E1E5EB` |
| Navigator outline | `#E1E5EB` |

### Corporate identity

Adopted 2026-12-13 (Step 31.2). **Status: complete; 22 of 22 manual checks passed and the branding survived the Desktop save unchanged ([validation.md](validation.md) §9.31).**

- Name **AdventureWorks**; logo concept **Alpine Corporate**: a minimalist geometric mountain outline with a navy main mountain and a subtle blue secondary mountain. No descriptor, tagline or Microsoft branding.
- The report shows the mark as a native **image** visual and the wordmark as a native **text box** (Segoe UI Semibold), so the lettering renders with Power BI's own fonts on every platform.

| Asset | Specification |
|---|---|
| [adventureworks-mark.svg](../assets/branding/adventureworks-mark.svg) (master) | `viewBox 0 0 143 85`, no fill, round line joins and ends. Accent path `M28 80 H60 L74 56 L89 80 H138`, `#1F6FD1`, stroke 5, drawn first; main path `M5 80 L48 10 L74 49 L94 24 L138 80`, `#0B2E59`, stroke 6, on top. Keep strokes ≤ 8 so the round ends stay inside the viewBox |
| [adventureworks-lockup.svg](../assets/branding/adventureworks-lockup.svg) | Design reference only: mark plus editable "AdventureWorks" text (56 px, Segoe UI Semibold). The text renders correctly only where Segoe UI is installed; do not use it as a report image |
| Registered report resource | `StaticResources/RegisteredResources/adventureworks-mark1797193456608.svg`, a byte copy of the master, registered once in `report.json` (`RegisteredResources`, type `Image`) and shared by all five pages. The first Desktop save (2026-12-13) kept its name and references unchanged |
| PNG variants | Deferred: no export tool is installed. Planned sizes: mark 108 × 64 and 216 × 128; full logo 480 × 96 and 960 × 192, transparent, for documentation only |

To change the logo, edit the master, copy it to `RegisteredResources` under a new suffixed name, and update the registration and the five image visuals.

Set a visual `stylePreset` only where a theme defines that preset for the visual type (`None` exists for tables and matrices only). Remove it when copying formatting to another type, otherwise Desktop reports `StylePresetDefinitionNotFound`.

## 3. Typography

| Element | Font | Size |
|---|---|---|
| Page title | Text box | 20 pt |
| Reporting context (date and calendar) | Segoe UI Semibold, primary, right-aligned | 15 |
| Visual title | Segoe UI Semibold, primary | 13 |
| Section heading (text box) | Text box | 12 pt |
| KPI value / label | Semibold / Segoe UI | 26 / 11 |
| Matrix values and row headers (main) | Segoe UI | 11 |
| Tables, axes, legends, data labels, slicers | Segoe UI | 10 |
| KPI card reference titles / values | Segoe UI Semibold / Segoe UI | 8 / 9 |
| Period comparison line | Segoe UI, secondary | 10 |
| Tooltip pages | Segoe UI | 8–9 |

**Accepted smaller-font exceptions** (space-saving; confirmed readable in manual validation, Step 31.3): Product Top 5 / Bottom 5 Products by Gross Profit tables, values 8 pt and titles 11 pt; Customer Territory Performance, Sales Representative Scorecard and Account Value Tiers, values 9 pt. Account Value Tiers keeps its explicit column widths with auto-size off.

## 4. Layout

Canvas 1600 × 940, Fit to Page, 24 px side margins. Positions are x, y, width, height.

| Zone | Position | Content |
|---|---|---|
| Header band | 0, 0, 1600 × 48 (z 500) | White rectangle shape (see Header below) |
| Logo mark | 24, 8, 54 × 32 (z 600) | Image visual, registered logo SVG |
| Wordmark | 86, 8, 172 × 32 (z 700) | Text box "AdventureWorks" |
| Navigator | 272, 8, 1264 × 32 (z 100000) | Page navigator (five analytical pages) |
| About button | 1544, 8, 32 × 32 (z 100100) | Information button to the About page; analytical pages only |
| Title | 24, 58, 480 × 40 | Page title (20 pt). 480 px shows the longest title, "Channel & Territory Performance", without scrolling or wrapping |
| Context | 516, 62, 920 × 32 | `Reporting Context Title`, right-aligned; ends at x 1436, 12 px before Reset. The longest text it can show ("As of September 30, 2013 \| Calendar year", or the "Select one As Of Date and one calendar type" message) needs under 500 px |
| Reset | 1448, 60, 128 × 36 | Reset Filters button |
| Slicer row | y 98, height 76 | Global slicers (§5) |
| Status line | y 178, height 22 | `Period Comparison Title` (left); warning indicator (right, 1136, 440 wide) |
| KPI row | y 204, height 140 | Six cards |
| Middle row | y 346–648 | Local selectors and headings (y 346–394), then visuals to y 648 |
| Bottom row | y 654, height 278 | Driver visuals |

The header geometry (title, context, Reset) is identical on every visible page; a new page copies it unchanged. Title (24–504), context (516–1436) and Reset (1448–1576) do not overlap. A title longer than "Channel & Territory Performance" (31 characters) needs the title widened and the context narrowed by the same amount.

### Header

The corporate header (band, logo, wordmark, navigator) is identical on every analytical page and on About, and sits above the page title; it moved no analytical visual. The analytical pages add the About button (Step 33). **Status: complete (Step 31.2, validated 2026-12-13).** The branding (5/5) and navigation (5/5) manual checks passed at the approved geometry.

| Element | Settings |
|---|---|
| Header band | `shape` rectangle, fill `#FFFFFF` (transparency 0), outline off; container background, border and padding off |
| Logo mark | `image` visual from the registered SVG (`general.imageUrl` → `ResourcePackageItem`), scaling `Fit`; container background, border and padding off; alt text "AdventureWorks logo" |
| Wordmark | `textbox`, "AdventureWorks", Segoe UI Semibold 16 pt, `#0B2E59`, left-aligned; container background, border and padding off. Text boxes have no vertical-alignment setting, so it is centred by geometry (32 px box, 8 px from the band's top and bottom) |
| Page navigator | Horizontal, 1264 px wide, cell padding 4, Segoe UI Semibold 10 pt; `pages.showHiddenPages` and `pages.showTooltipPages` explicitly `false`; z 100000 on every page |
| About button | `actionButton`, built-in `information` icon (navy `#0B2E59`, 18 pt, line weight 2, centred; accent `#1F6FD1` on hover and press); fill white, `#F4F6F9` on hover, `#E1E5EB` on press; no text or outline; action `PageNavigation` to About; tooltip "About"; alt text "About this report"; z 100100, tab order 110. Not on the About page |

Navigator states:

| State | Fill | Text | Outline |
|---|---|---|---|
| Default (inactive) | `#F4F6F9` | `#0B2E59` | `#E1E5EB`, 1 px |
| Hover | `#E1E5EB` | `#0B2E59` | as default |
| Selected (current page) | `#0B2E59` | `#FFFFFF` | as default |

Five tabs share 1264 px (about 253 px each); the longest label, "Reseller & Sales Force Analytics", fits on one row at 10 pt (manual check, Step 33). If a longer label or wordmark is ever needed, the textbox can grow to 184 px (to x 270) without touching the navigator.

### Navigator page visibility (Step 33)

- Hiding a page (`visibility = HiddenInViewMode`) does not by itself remove it from the navigator. Set the navigator's `pages.showHiddenPages = false` and `pages.showTooltipPages = false` explicitly on every navigator; do not rely on defaults ([validation.md](validation.md) §9.39).
- `pages.showByDefault` and the per-page `pages.showPage` are not used.
- The navigator has room for five tabs. A sixth visible tab wrapped into two rows with a scrollbar, even at padding 2 and 9 pt. Reach additional informational pages through header buttons instead.

## 5. Slicers

Global slicers, in this order and position on every page:

| Slicer | Field | Style | Selection | Default | x, width |
|---|---|---|---|---|---|
| Month Ending | `Param_AsOfDate[As Of Label]` | Dropdown | Strict single, no Select all | Saved selection `Latest` (the approved cutoff) | 24, 200 |
| Reporting Period | `Param_ReportingPeriod` | Horizontal list | Single, required | YTD | 236, 420 |
| Calendar | `Param_CalendarType` | Horizontal list | Single, required | Fiscal | 668, 212 |
| Sales Channel | `Dim_SalesChannel[Sales Channel]` | Dropdown with Select all | Multi | All | 892, 228 |
| Sales Territory | `Dim_SalesTerritory[Sales Territory Region]` | Dropdown with Select all | Multi | All | 1136, 228 |
| Product Category | `Dim_Product[Category]` | Dropdown with Select all | Multi | All | 1380, 196 |

- **Month Ending rule for every page, including future pages:** `strictSingleSelect = true` (no Select all, never empty), sync group `MonthEnding`, the field `Param_AsOfDate[As Of Label]` (sorted by As Of Date, descending): the cutoff row is labelled **Latest** and every other month-end shows `yyyy-mm-dd`; a **saved selection** of `'Latest'` (`objects.general.filter`), and the page Reset Filters bookmark stores the same selection (`merge.general.filter`). `Latest` is a stable key built from the SQL-backed `Is Reporting Cutoff` flag, so it follows the approved cutoff with no slicer or bookmark change. The Reporting Context Title still shows the actual date. Measures that read the date must treat a filter on `As Of Label` as a selection (`[Effective As Of Date]` does). Measures keep their defensive logic for invalid or empty date contexts.
- Global slicers are **synchronized** across pages (sync groups `MonthEnding`, `ReportingPeriod`, `CalendarType`, `SalesChannel`, `SalesTerritory`, `ProductCategory`). Local selectors are never synchronized.
- **Exception: the Reseller page's Reporting Period slicer** (Step 36.3.4) offers MTD, QTD, YTD and R12M only, default YTD, and is **not** in the `ReportingPeriod` sync group, so a Daily or WTD selection elsewhere cannot reach the page. Quota has complete quarters only. The other four pages keep six periods and stay synchronized. A period chosen on one side does not carry to the other.
- A locked, hidden filter on `Param_AsOfDate[Executive Overview Selectable] = True` restricts selectable dates. It is currently report-level; a future page with a different date profile requires moving it to page level. Customer Analytics uses the same month-end profile.
- **Local selectors** (KPI, trend type) are headerless single-select dropdowns, 48 high, directly above the visual they control. Field-parameter slicers must be single-select and saved with a value, because they have no model default.

## 6. KPI cards

Six cards per analytical page, each 242 × 140 at x = 24, 286, 548, 810, 1072, 1334. Each KPI is **one native card visual** (`cardVisual`) with reference labels (all 30 since Step 36.3.4). It replaced the earlier three layers (rectangle, card, comparison matrix). The prototype was accepted in the Power BI Service (Step 36.3.3); acceptance of all 30 cards there is pending.

| Element | Standard |
|---|---|
| Container | One `cardVisual`, 242 × 140: white background, 1 px `#E1E5EB` border, no radius, title, shadow, accent bar, outline or divider; padding top 12, bottom 8, left and right 2; report-page tooltip |
| Primary value | A current-year measure (for example `Net Sales CY`), **no** `Calc_Comparison` visual filter (it would blank the variance color measures); 26 pt, centered, no display units |
| Primary label | 11 pt, above the value, centered |
| Reference labels | Below, arranged as columns, centered; padding before and after the divider and outer padding 0 |
| Reference titles | Custom text, Segoe UI Semibold 8 pt, `#605E5C` |
| Reference values | Segoe UI 9 pt, regular, `#252423`; numeric values use display units none (0 decimals for whole numbers) |
| Conditional colors | Variance values take their font color from the metric's variance color measure; PY is not colored |
| Blank values | Primary: card default (`--`). PY: blank. Variance and Variance %: `N/A` |
| PBIR selectors | `referenceLabel`: `data` wildcard `matchingOption` 0, `metadata` = the primary queryRef, `id`, `order`. A measure-driven color needs the same wildcard selector |

Three compositions:

| Cards | Reference labels |
|---|---|
| Standard (23) | PY · Variance · Variance % |
| Percentage metrics (6): Gross Margin % ×4, Returning Customer Share %, Quota Attainment % | PY · Variance in percentage points (`pp`); no relative variance |
| At-Risk Accounts (1) | Year earlier · Change (an increase is unfavorable); both blank when unavailable |

**A numeric variance label must be bound to a numeric measure.** A reference label converts number-like text back to a number: the text `+127` was shown as `127.00`. Numeric variance measures therefore use the `Var` calculation item with a signed format string (`+#,0;-#,0;#,0` or `+#,0.00;-#,0.00;#,0.00`) and display units none. Text that is not number-like (`+68.0%`, `+3.1 pp`, `N/A`, `N/M`) is kept as it is.

**Measure naming.** `<Metric> CY`, `<Metric> PY`, `<Metric> Variance`, `<Metric> Variance %`, all hidden, in `KPI Comparison\<Metric>`. Existing `… CY` / `… PY` measures are reused. Each new one is a single `CALCULATE` over the base measure ([metrics.md](metrics.md) §10.3).

**Status text (Quota Attainment only).** Reference labels cannot carry a full-width line (a third column truncates it; rows clip it). A separate one-line card, 236 × 17 at y 325, sits on top with the same tooltip.

After changing a card measure or a base measure, run `dax/validation/run_kpi_card_checks.ps1`, and for quota rules `run_quota_card_checks.ps1`.

## 7. Charts and tables

| Element | Standard |
|---|---|
| Titles | Name the metric and the breakdown. Use title measures where the content changes with a selector |
| Current vs prior year bars | Clustered bar, CY primary and PY gray, legend top, sorted by CY descending, value axis hidden. **The label at the end of the CY bar is Net Sales Variance %** (hidden measure `Net Sales CY Variance Label`: its value is Net Sales CY, its dynamic format string prints the variance text); the PY bar has no label. Category, channel and region charts (Step 36.3.7). A report-page tooltip lists the dimension value, CY, PY, Var and Var % once (§9) |
| Gains and declines bar | Top 5 positive and top 5 negative changes in one diverging bar, sorted descending, favorable green and unfavorable red, data labels with sign, value axis hidden; ranks at the current drill level. Every measure in the visual (value, color, tooltips) is blank for non-contributors. Do not use a visual-level measure filter: on a drillable axis it is evaluated at the lowest level |
| Dimension tables | CY, PY, Var, Var %, right-aligned, variance colored, totals off, rows with no CY and no PY hidden. Territory table |
| Period matrix | `Param_ReportingPeriod` rows, `Calc_Comparison` columns (`CY`, `PY`, `Variance`, `Variance %`), totals off |
| Trend line | `Dim_Date[Month Year]` axis; Current Year solid 3 px with markers, Prior Year dashed 2 px gray; legend top right; no axis titles; automatic Y minimum; **smoothed interpolation** (`lineChartType` smooth, `interpolationSmooth` monotoneX, which does not overshoot the data points). Exception: the Reseller quarterly quota combo chart stays linear, because quota is a discrete quarterly target (Step 31.3, validated) |
| Comparison values | In visuals that **cannot** cross-filter (cards, period matrix, trend), `Calc_Comparison` columns and filters are allowed. In visuals that **can** cross-filter, use explicit measures (for example `Net Sales CY`); see §12 |

### Small multiples with independent Y scales (line chart)

*Reusable pattern. Channel & Territory no longer uses it (Step 26.1 replaced it with one combined line); keep it for future pages.*

Configuration accepted in Desktop (Channel & Territory Performance trend):

| Setting | Value |
|---|---|
| Fields | Small multiples (`Rows`) = the splitting field; **Legend (`Series`) empty** (the same field in both gives "Data shapes must contain at least one group or calculation that outputs data") |
| `valueAxis.sharedAxis` | `false` (Y axis not shared) |
| `valueAxis.scaleToFit` | `true` (Scale to fit), **added by Desktop and required for each panel to scale to its own data**; `sharedAxis` alone was not enough |
| `valueAxis.show` | `true`, 9 pt, so each panel shows its own scale |
| `smallMultiplesLayout` | `layoutType` `'custom'`, `rowCount` `2L`, `columnCount` `1L` (integer literals with the `L` suffix; plain numbers were ignored and 4 rows appeared) |
| `subheader` | panel titles on: Segoe UI Semibold 10 pt, navy, top |
| `dataPoint` | one fill (navy); per-panel colors need a Legend field and are not used |
| Subtitle | state that each panel has its own Y scale |

Independent scales hide cross-panel magnitude differences, so pair them with a visual that shows levels on a common scale.

### Table and matrix sizing (Step 36.3.7)

- **Grow to fit** (`columnHeaders.autoSizeColumnWidth = true` with `columnAdjustment = 'growToFit'`, no `columnWidth` entries) is the default for analytical tables and matrices, compact tooltip tables and small summary tables. Every analytical pivot table, the Top 5 / Bottom 5 tables, Account Value Tiers and the Value Tier tooltip tables use it.
- **Custom widths** (autosize off, one `columnWidth` per column) are kept only for precision layouts: the Category, Channel and Region Sales tooltips and the other note tooltips sized in Step 36.3.5, which the Service rendered correctly. Do not replace them wholesale.
- Grow to fit sizes each column to its content, including its header on one line. The columns must therefore fit the visual width: shorten headers rather than relying on word wrap, which Grow to fit does not apply. In the Service, headers of custom-width columns wrapped excessively; the Value Tier tooltip headers are now short and carry their definitions in the notes text.
- Leftover `columnWidth` entries on an autosize table are removed so the definition has one sizing mode.
- **Full numbers in matrices (Step 36.3.8).** The Recency by Frequency matrix shows full whole numbers with thousands separators (no K or M) for every selector option, in cells and totals; the matrix is 768 px wide so all columns fit without scrolling. This applies to that matrix and its display measures only; KPI cards and other visuals keep their approved formats.
- **Shared category groups.** Two visuals that show the same grouping (purchase frequency: 1, 2, 3, 4, 5, 6+ orders) use one disconnected table for the labels and boundaries, even where their time contexts differ; the subtitle or documentation states the context.

### Bar thickness (Step 36.3.8)

Bars of the clustered bar charts match in **rendered** thickness, measured in Desktop, not in padding percentage: the reference is Executive Overview *Net Sales by Product Category* (21 px rendered). Charts with fewer or taller categories get a larger `categoryAxis.innerPadding` (Executive Net Sales by Channel 54, Channel & Territory Net Sales by Channel 59, against 10 for the four-category reference). Re-measure after changing a chart's size or category count.

### Corner radius

Static text boxes that sit beside slicers use the theme radius (6) so the row is uniform (Customer Analytics Sales Channel, Step 36.3.8).

## 8. Formatting

- No currency symbols or codes. Amounts and counts: whole numbers with thousands separators. Percentages: one decimal. Margin variance: `pp`.
- Variances carry an explicit + or −. Unavailable shows **N/A**; not meaningful shows **N/M**. Values are never replaced with zero.
- Variance color follows the model's favorable direction, never the sign alone.
- **Colors on totals and subtotals** (Step 31.3, validated in Desktop): conditional font colors apply to totals and subtotals as well as values (`dataViewWildcard.matchingOption` 0) where the color measure is valid at aggregate level. That means it uses ratios of sums or additive values, with no row-only guard. Applied to Channel Performance, Sales Territory Performance, the Product matrix (Net Sales Change and Var %), the Sales Representative Scorecard and Account Value Tiers. Exceptions: the Customer Analytics heatmap totals stay uncolored (by design), and the Product matrix GM % Change rule keeps its original setting (option 1, values only). Its existing formatting passed manual validation and is not changed.
- Profit is labeled standard-cost based.
- Number formats come from the model, not from per-visual settings.

## 9. Tooltips

| Tooltip | Size | Content |
|---|---|---|
| KPI card and matrix report-page tooltips | 420 wide; height per longest note | Reporting period (`Period Comparison Title`), then the warnings for that metric |
| Consolidated notes (warning indicator) | 420 wide; height per longest note | Every applicable warning once, with the metrics it affects |
| Driver visuals (default tooltip) | — | CY, PY, Var, Var % |
| Executive Net Sales by Channel and by Product Category (report page) | as Channel Sales below | Dimension value, CY, PY, Variance, Var % |
| Account Value Tiers | 480 × 434 | Snapshot and owner method, tier name, classification rule, accounts, T12M Net Sales, share, Gross Profit and Margin % |
| Trend (default tooltip) | — | Values and `Trend Tooltip Basis`; no variance or warnings, for performance ([validation.md](validation.md) §9.10) |

**Tooltip alignment (adopted 2026-12-13, Reseller & Sales Force Analytics):** in tooltip-page tables, metric labels (column headers) stay left-aligned and numeric values are centered (`columnFormatting.alignment` Center, applied to values only). Numeric columns are no wider than needed (about 110 px at most) so a value sits close to its label; headers wrap. Text columns (notes, periods) stay left-aligned. Numeric formats and conditional colors are unchanged. Analytical tables and matrices keep their own (right) numeric alignment. Adopted on the Channel & Territory tooltips (Channel Sales, Region Sales) in Step 31.3 (validated). Final specification for both: canvas 476 × 112, Actual Size; table 460 × 100 at x 8; columns label 104 px, Current year / Prior year / Variance 88 px each, Var % 76 px (444 px); auto-size off; header word-wrap on; **value word-wrap off**; numeric values centered, labels left-aligned. The first build (380 px page, 68 px numeric columns, value wrap on) wrapped and clipped values in Desktop. A tooltip table with several numeric columns needs about 88 px per full amount at 9 pt; widen the page rather than abbreviate values. The other tooltip pages hold text tables only.

**One value once.** A clustered bar with CY and PY series repeats values in the default tooltip (the hovered series plus the tooltip fields). Where the tooltip must read the same on both bars, use a report-page tooltip and leave the visual's Tooltips field empty (Step 36.3.4).

**Size for the longest text** (Step 36.3.5). A tooltip cannot be scrolled. Note pages are 420 wide with a 404 table and a 388 text column; table height is 36 + (longest wrapped lines + 2) × 17, where the longest text is taken across As Of Date, calendar, period and channel. Check it in Desktop with that longest text forced in. A new or longer warning rule needs the affected pages resized.

**Alignment of descriptive text.** Text stays left-aligned. A message held by a numeric measure (Active Accounts, New Accounts) is right-aligned by default and needs an explicit Left alignment.

**Buttons.** The Reset Filters buttons have the action tooltip "Restore default filter selections"; the information button, "About".

Tooltip pages use a white background, Actual Size, and are hidden.

## 10. Warnings

- Every page that shows a variance shows one compact indicator in the status line, with the full text in its tooltip. It is blank when nothing applies.
- Warning text comes only from `Calc_Comparison[Comparison Message]`. Never write warning logic in a report.
- `Comparability Notes` covers the Executive Overview KPIs and `Product Comparability Notes` the Product Performance KPIs. A page with other metrics needs its own consolidation measure.

## 11. Reset Filters bookmark

- One button per page, top right, accent fill with white semibold text; action tooltip "Restore default filter selections".
- Its bookmark applies to **selected visuals only**: the page's slicers and its cross-filtering visuals. It stores their selection, single-select setting and sort.
- Data on; Display and Current page off.
- Do not apply it to all visuals: this cleared visual filters, sorts and the locked date filter ([validation.md](validation.md) §9.10).
- **Target only what holds user state:** slicers, and visuals a user can select in, drill or re-sort. Never target cards, titles, text, shapes or buttons.
- **A targeted visual with visual-level filters (Top N, comparison and so on) must have them stored in the bookmark.** Otherwise applying it clears them ([validation.md](validation.md) §9.14). Store them under `visualContainers.<visual>.filters.byExpr`.
- **Visual filters and bookmark filters use different schemas.** Never copy a `filterConfig` entry as is:

  | Property | Visual file (`filterConfig.filters[]`) | Bookmark (`filters.byExpr[]`) |
  |---|---|---|
  | `name`, `type`, `filter` | Same | Same |
  | Filtered field | `field` | `expression` |
  | `howCreated` | Text, for example `"User"` | Number: `1` for a user-created filter |
  | `isHiddenInViewMode` | Allowed; keep it | **Not allowed**; Desktop reports a schema error |

- The report validator skips bookmark schema checks when it cannot fetch the declared version (2.2.0 is not published). To check, validate a **copy** of the report whose bookmark `$schema` points to 2.1.0.
- Update the bookmark whenever a targeted visual's filter or sort changes.
- Test: click Reset Filters, confirm every filtered visual still shows its filtered result, and only then save.
- Reset Filters restores **data state for its targeted visuals only**. It does not necessarily restore authored visual configuration: sorting, column widths and auto-size, or labels. Drill level and expansion on hierarchy visuals are restored through the bookmark entries described in §2 (Hierarchy default level). A Desktop save can persist such changes, whether from serialization or from interaction during testing (Step 31.2 restored seven unrelated visuals; [validation.md](validation.md) §9.31).

**Desktop save safeguard.** Before a Desktop save, capture hashes and a snapshot of the report and model definitions. After the save, compare every file, accept serialization-only changes (property order, schema version), and restore, or explicitly approve, any change to visual configuration, sorting, widths, labels, expansion state, filters, bookmarks or model content before committing.

## 12. Visual interactions

| Source | Behavior |
|---|---|
| Driver visuals (breakdowns by a business dimension) | **Cross-filter** (not highlight) all other visuals |
| KPI cards, text cards, period matrix, trend | No effect on other visuals |
| Reporting Period slicer | Does not filter the period matrix or the trend |
| Local selectors (KPI, trend type, lifecycle and value metric) | `DataFilter` to the one visual they control, `NoFilter` to every other data visual |

**Local selectors are restricted explicitly** (Step 36.3.4; eight selectors). Unset interactions default to filtering. Add the restriction for every new data visual on a page that has a selector. Title measures follow the selector because they read it in their own visual's filter context only where the interaction allows it, so include any title visual that must react.

Visuals that evaluate comparison windows must not be sliced by `Dim_Date` attributes; only trend items use a month axis.

**Never give a cross-filtering visual a `Calc_Comparison` filter, field or legend.** The filter travels with the user's selection: `… CY` measures in other visuals then return all-history totals, and visuals with their own comparison filter go blank ([validation.md](validation.md) §9.15).

- Use explicit measures in the source visual, and make any text tooltip measure blank where the value is blank.
- The same applies to a `Calc_Comparison` filter in the Filters pane at page or report level: do not add one.
- Test every new cross-filtering visual: select in it and compare the other visuals with the equivalent slicer selection.

## 13. New page checklist

1. Header, global slicers and status line copied from Executive Overview.
2. Locked date-profile filter in effect.
3. Interactions set per §12.
4. Page-specific Reset Filters bookmark; slicer defaults verified.
5. Warning indicator and tooltips for every metric shown with a variance.
6. Profit labels and formats per §8.
7. Page spec in `docs/specs/`.
8. Header copied with the About button for an analytical page; a hidden page is confirmed absent from the navigator (§4, Navigator page visibility).

## 15. Visual titles and subtitles (Step 36.3.7)

- Title = what the visual shows, in business terms (`Net Sales by Channel`, `Channel Performance`, `Regional Sales Gains and Declines`). No parenthetical notes or `label:` hints in titles. Dynamic titles state the selected KPI, trend type and period (`Monthly Net Sales Trend, FY2013`).
- **Subtitle = the business question the visual answers**, a short natural sentence ending with "?", one line at the visual's width, 9 pt gray, not repeating the title or legend. Where a metric selector exists the question is metric-neutral. Methodology, comparability and label notes do not go in the subtitle: they go in the visual's accessible description (alt text) and, where one exists, its tooltip.
- Snapshot visuals use a measure that returns the question, or the snapshot-context message when no snapshot exists for the Month Ending date, so a blank chart is always explained. A subtitle measure must be self-contained (it must not call another text measure; Desktop then shows the title).
- Exempt: KPI card titles, slicer captions, navigation, decoration, the About page, and the compact *Top 5 / Bottom 5 Products by Gross Profit* tables (136 px high, title only).
- Do not mention retired designs in titles or subtitles.

| Page | Visual title | Subtitle |
|---|---|---|
| Executive Overview | Net Sales by Reporting Period vs Prior Year (dynamic) | How are periods tracking against last year? |
| | Net Sales: Monthly, FY vs FY (dynamic) | How is performance trending? |
| | Net Sales by Channel | Which channels are driving growth? |
| | Net Sales by Product Category | Which categories are driving growth? |
| | Net Sales by Sales Territory | Which territories are growing? |
| Product Performance | Product Performance by Category, Subcategory and Product | Which categories and products drive performance? |
| | Product trend (dynamic) | How are product results trending? |
| | Product Sales vs Gross Margin % | Which products combine high sales and margin? |
| | Top Product Sales Gains and Declines | Which products are rising or falling? |
| Channel & Territory | Net Sales by Channel | Which channels are driving growth? |
| | Channel Performance | How do channels compare? |
| | Channel trend (dynamic) | How are channels trending? |
| | Sales Territory Performance | How are territories performing? |
| | Net Sales by Region | Which regions are driving growth? |
| | Regional Sales Gains and Declines | Where are sales rising or falling? |
| Customer Analytics | Monthly Active Consumers: New vs Returning | Are new or returning customers driving activity? |
| | Customer Purchase Frequency | How often do customers purchase? |
| | Recency by Frequency | Which customers have gone quiet? |
| | Customer Concentration | How concentrated is customer value? |
| | Customer Territory Performance | How do customers differ by territory? |
| Reseller & Sales Force | Sales Representative Scorecard | How are sales teams performing? |
| | Quarterly Sales vs Quota | Are sales teams meeting targets? |
| | Net Sales Growth Bridge | What explains the change in sales? |
| | Account Status by Observed Owner | Which accounts are active or inactive? |
| | Account Value Tiers | Which accounts drive the most sales? |

**Relocated methodology** (accessible description of each visual): the current-year and prior-year bar colors and the label meaning (the four bar charts); solid and dashed lines (trends); top 5 gains and declines at the level shown (Product); every region, largest gain first (Regional); expandable hierarchy (territory tables); combined selected channels (Channel trend); profit at standard cost (Channel Performance); first observed purchase basis (Customer Territory); snapshot as-of rule and decile fixing (Customer Concentration, Recency); new = first observed purchase in the month (Monthly Active Consumers); credited representative and complete-quarter quota rule (Scorecard); in-progress quarter (Quarterly Sales vs Quota; the quarter status is also in its tooltip); Total = current-year Net Sales (Bridge); inferred owner (Account Status); tier rule (Account Value Tiers, whose tooltip states each tier's rule and the declining, T12M and standard-cost definitions).

- Title = what the visual shows, in business terms (`Net Sales by Channel`, `Channel Performance`, `Top Regional Sales Gains and Declines`). No parenthetical notes or `label:` hints in titles.
- Subtitle (9 pt, gray) = comparison basis, label meaning, calculation method or behavior (for example `Current vs prior year; label shows Variance %`). Keep it to one line at the visual's width.
- Dynamic titles state the selected KPI, trend type and period (`Monthly Net Sales Trend, FY2013`).
- Do not mention retired designs (small multiples, per-channel panels) in titles or subtitles.

## 14. Development lessons (Customer Analytics, 2026-12-12)

The rules these lessons led to are in CLAUDE.md (Model Metadata Safeguard, Desktop File Safeguard); this section records why.

- **Sort-by columns need attribute hierarchies.** In Step 28.2, the hidden sort-by columns `Order Type Sort`, `Recency Band Sort` and `Frequency Band Sort` had `isAvailableInMdx: false`. Desktop failed with "invalid column ID", then "does not have an attribute hierarchy enabled" ([validation.md](validation.md) §9.21). Hiding a column is fine; disabling its attribute hierarchy is not, when it is a sort-by target or source, a field-parameter group-by column or a hierarchy level.
- **Offline parsing is not Desktop compatibility.** The MCP folder parse accepted the model above, but Desktop rejected it. A model change counts as validated only after Desktop opens it and a refresh succeeds. Treat the offline parse and `check_model_metadata.ps1` as pre-checks ([validation.md](validation.md) §8, BPA-02).
- **One heatmap scale per matrix (Step 36.3.9).** The range of a conditional-format scale must remove the cell's filters on **every** grouping column of the matrix, including the hidden sort-by columns the visual adds (`Recency Band Sort`, `Purchase Frequency Sort`): a leftover sort filter confines the scale to the cell's own row or column. Test with a query grouped like the matrix (label and sort column), not by the label alone. Totals and blanks stay uncolored; zero and negative values are colored.
- **Heatmap scale range comes from the visual's cells, not `ALLSELECTED`.** In a matrix cell, `ALLSELECTED` over the row and column band columns did not return the set of visible cells, so every cell scaled against itself and showed one colour. Build the range with `CALCULATETABLE ( ADDCOLUMNS ( SUMMARIZE ( fact, row band, column band ), … ), REMOVEFILTERS ( row band, row sort, column band, column sort ) )`. This keeps slicer and territory filters, so the scale follows the selection. Guard totals with `ISINSCOPE`. Check every cell's exact expected colour, not distinct-colour counts: near-equal values can share one 8-bit colour.
- **PBIR selector z-order.** A selector placed over a chart must have a higher `z` than the chart (here 95000/96000; page navigator 100000), or it renders behind the chart and cannot be clicked. Dropdown slicers need at least 48 px height.
- **Numeric dynamic format strings and comma scaling.** Visual-level automatic display units did not apply to a matrix whose values come from a field parameter. Use a measure with a dynamic format string that keeps the value numeric (no `FORMAT()`), and set the visual's display units to None. A scaling comma divides by 1,000 only when it is **immediately left of the decimal point** (or at the end with no decimals): `#,0,,.00"M"` and `#,0,."K"` are correct, while `#,0.00,,"M"` prints the commas literally. Switch to millions at 999,500 so 1,000K never appears.