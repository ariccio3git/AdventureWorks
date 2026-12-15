# Executive Overview: Report Specification

**Status:** business requirements finalized and stakeholder-approved. Technical architecture approved ([architecture.md](../architecture.md)). Theme and layout approved and the report built (2026-12-10); final acceptance passed. Results and accepted limitations are in [validation.md](../validation.md) §9.10–§9.11.

This file holds report behavior only. Metric, calendar, date, period, trend, variance and comparability rules are in [metrics.md](../metrics.md). Architecture is in [architecture.md](../architecture.md).

Content is **Approved** unless labeled **Proposed** or **Open**.

## 1. Objective

**Primary question:** "Where is the business at today?"

- How is the business performing?
- How does performance compare with the prior year?
- What is driving business performance?
- Which areas require executive attention?

**Open (design):** how to draw attention to areas without thresholds or targets.

## 2. Components

| Component | Content |
|---|---|
| KPI cards | Net Sales, Gross Profit, Gross Margin %, Orders, Units Sold, Active Customers (native cards, [design standards](../report-design-standards.md) §6) |
| Performance matrix | All six reporting periods |
| Historical trends | Selectable trend type and metric |
| Channel performance | Internet and Reseller |
| Territory performance | Sales territories |
| Category performance | Product categories |

A hybrid executive layout on one 1600 x 940 page (900 before the page navigator was added, 2026-12-10), the first page of the multi-page report. The top 48 px hold the corporate header shared by every page: logo, wordmark and native page navigator (Step 31.2; [report-design-standards.md](../report-design-standards.md) §2 Corporate identity and §4 Header). Theme: [adventureworks-executive.json](../../assets/themes/adventureworks-executive.json).

## 3. Slicers and the As Of Date

| Slicer | Selection | Default |
|---|---|---|
| Month Ending (sets the effective As Of Date) | Single | 2013-11-30, the approved reporting cutoff |
| Reporting Period (Daily, WTD, MTD, QTD, YTD, R12M) | Single | YTD |
| Calendar Type (Fiscal, Calendar) | Single | Fiscal |
| Sales Channel | Multi | All |
| Sales Territory | Multi | All |
| Product Category | Multi | All |

- A **Reset Filters** control restores these defaults.
- Month Ending offers **month-end dates only**, from 2012-12-31 to the approved cutoff. There is no partial-month reporting.
- Selecting Internet does not change the date granularity.
- Date selection and reporting period are independent: Daily and WTD are measured relative to the selected month-end.
- The user can select an earlier month and reset to the default.
- The effective reporting date is displayed prominently.

## 4. Performance matrix

- Shows all six periods at once; the Reporting Period slicer does not restrict it.
- Provides CY, PY, absolute variance and, where applicable, relative variance, with metric-specific formatting.
- **Preferred layout:** the six reporting periods on rows; CY, PY, Var and Var % on columns; one selectable KPI (default Net Sales). The model also supports other orientations.

The matrix KPI and the trend metric are **selected independently** (approved 2026-12-09). Neither selection changes the six KPI cards.

## 5. Historical trends

- Three selectable types: **Monthly CY vs PY** (default), **Trailing 12 Months**, **Cumulative YTD**, as defined in [metrics.md](../metrics.md) §6.
- Completed months only. Monthly and Cumulative YTD keep the full prior year; Trailing 12 Months shows CY and PY.
- Metric selector for all six primary KPIs; default **Net Sales**.
- Tooltips distinguish full prior-year context from the comparable prior-year value used for variance. They do not show variance or monthly warnings (performance limitation, [validation.md](../validation.md) §9.10).
- Series are labeled **Current Year** and **Prior Year**.
- Respects business dimension selections and, where applicable, Calendar Type. Ignores Reporting Period.
- Missing data is not converted to zero.

## 6. Interactions

Chart selections **cross-filter** by default. Channel, territory and category selections filter the other applicable visuals and the KPI cards.

| Component | Reporting Period | Month Ending | Channel, Territory, Category |
|---|:-:|:-:|:-:|
| KPI cards | ✓ | ✓ | ✓ |
| Channel, territory, category performance | ✓ | ✓ | ✓ |
| Performance matrix | — | ✓ | ✓ |
| Historical trends | — | ✓ | ✓ |

**Open (design):** detailed interaction exceptions.

## 7. Warnings and formatting

- Recorded CY and PY actuals are shown for every period; blank means no recorded transactions.
- Show every mathematically valid variance. Display the warnings in [metrics.md](../metrics.md) §8 **contextually** (`Comparison Message`), only where and when they apply, not on every visual.
- Use compact, context-sensitive warning indicators; because most selectable PY comparisons cross the internet composition change, show one compact indicator per affected metric.
- Unavailable variances display **N/A** and relative variances with zero or negative PY display **N/M**; the underlying numbers stay blank.
- With the default All-channel selection, Daily and WTD variances are shown with a warning because Reseller is included ([metrics.md](../metrics.md) §8).
- Conditional formatting shows favorable, unfavorable and neutral performance.
- Negative Gross Profit is shown as calculated.
- Profit measures are labeled standard-cost based.
- Monetary values carry no currency symbol or code.
- Number formats follow [metrics.md](../metrics.md) §7. Visual titles bind to `Matrix Title`, `Trend Title`, `Reporting Context Title` and `Period Comparison Title` ([architecture.md](../architecture.md) §7.8). Colors come with the theme and are not defined in the model.

## 8. Out of scope

Quotas and targets, finance and budgets, inventory, and employee analytics ([architecture.md](../architecture.md) §2).

## 9. Technical design

Built; see [architecture.md](../architecture.md) §8–§10.

- `Param_AsOfDate` with the Executive Overview date profile (month-ends from 2012-12-31 to the cutoff); no selection means the approved cutoff.
- `Param_ReportingPeriod`, `Param_CalendarType`, `Param_TrendType` and the `Param_MatrixKPI` and `Param_TrendKPI` field parameters, with `Calc_Comparison` for CY, PY, Var and Var %.
- A bookmark-based Reset Filters button that restores slicer defaults and clears driver selections. The bookmark applies to selected visuals only.
- Hidden tooltip pages: one consolidated warning list (indicator), one per KPI card and one for the performance matrix. Each shows the reporting period.
- Numeric measures that return blank, with N/A and N/M shown by separate display logic (format strings cannot display text for blank values).

## 10. Acceptance checks

Run as part of the validation framework in [validation.md](../validation.md).

- Every KPI and period reconciles to independent SQL for CY and PY.
- Defaults, reset, date limits and the §6 interactions work as specified.
- Only month-ends are selectable, and prior-year month-end alignment is correct, including 2013-02-28.
- Variances are blank only for mathematical reasons (N/A, N/M); warnings appear only in applicable contexts, and unaffected channels receive none.
- Cumulative distinct counts match SQL distinct counts over the same range.
- Each variance case and comparability condition is exercised.

## 11. Step 36.3.7 refinements (2026-12-15)

*Net Sales by Channel* and *Net Sales by Product Category*: the label at the end of the current-year bar is Net Sales Variance % (signed; N/A and N/M preserved); the prior-year bar has no label; bar lengths are CY and PY Net Sales; slightly thicker bars. Subtitles are business questions ([report-design-standards.md](../report-design-standards.md) §15); *Net Sales by Sales Territory* has tightened container spacing so its ten rows fit with the subtitle.
