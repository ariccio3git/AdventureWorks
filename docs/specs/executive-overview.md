# Executive Overview: Report Specification

**Status:** business requirements finalized and stakeholder-approved. Wireframe, theme and technical design are not approved; nothing is built.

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
| KPI cards | Net Sales, Gross Profit, Gross Margin %, Orders, Units Sold, Active Customers |
| Performance matrix | All six reporting periods |
| Historical trends | Selectable trend type and metric |
| Channel performance | Internet and Reseller |
| Territory performance | Sales territories |
| Category performance | Product categories |

A hybrid executive layout. Placement, theme and wireframe will be approved later.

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

**Open (design):** whether to use a primary metric selector.

## 5. Historical trends

- Three selectable types: **Monthly CY vs PY** (default), **Trailing 12 Months**, **Cumulative YTD**, as defined in [metrics.md](../metrics.md) §6.
- Completed months only. Monthly and Cumulative YTD keep the full prior year; Trailing 12 Months shows CY and PY.
- Metric selector for all six primary KPIs; default **Net Sales**.
- Tooltips distinguish full prior-year context from the comparable prior-year value used for variance.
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
- Apply the warnings and variance blanking in [metrics.md](../metrics.md) §8 **contextually**, only where and when they apply, not on every visual.
- Because most selectable PY comparisons cross the internet composition change, use one compact indicator per affected metric (**Proposed**).
- Conditional formatting shows favorable, unfavorable and neutral performance.
- Negative Gross Profit is shown as calculated.
- Profit measures are labeled standard-cost based.
- Monetary values carry no currency symbol or code.

## 8. Out of scope

Quotas and targets, finance and budgets, inventory, and employee analytics ([architecture.md](../architecture.md) §2).

## 9. Proposed implementation approaches

None is approved or built; they are inputs to technical design.

- A disconnected month-end selection table and one measure resolving the effective date.
- Disconnected tables or field parameters for period, calendar type, trend type and trend metric.
- A bookmark-based Reset Filters button.
- Numeric measures that return blank, with N/M and N/A applied only in display formatting.

## 10. Acceptance checks (**Proposed**)

- Every KPI and period reconciles to independent SQL for CY and PY.
- Defaults, reset, date limits and the §6 interactions work as specified.
- Only month-ends are selectable, and prior-year month-end alignment is correct, including 2013-02-28.
- Variances are blank only in affected contexts; unaffected channel contexts still show them.
- Cumulative distinct counts match SQL distinct counts over the same range.
- Each variance case and comparability condition is exercised.
