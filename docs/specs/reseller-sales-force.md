# Reseller & Sales Force Analytics: Page Specification

**Status:** **Complete (2026-12-13).** SQL foundation (Step 29.2, [validation.md](../validation.md) §9.26), semantic model (Step 29.3, §9.27), page (Step 29.4, §9.28), manual validation 49 of 50 with the remaining defect corrected and final visual confirmation 10 of 10 (Step 29.5, §9.29–§9.30). Design approved 2026-12-12. Published to the Power BI Service and to the web (Step 36, 2026-12-15; [validation.md](../validation.md) §9.53).

Page behavior and the design for the model work. Metric definitions: [metrics.md](../metrics.md) §10. SQL objects: [architecture.md](../architecture.md) §5.6. Profiling: [data-discovery.md](../data-discovery.md) §13.

## 1. Objective

**Audience:** reseller sales directors and regional sales managers. B2B accounts and the sales force; it does not repeat Customer Analytics (consumers) or Channel & Territory Performance (channel and region mix).

1. Which representatives are on or behind quota?
2. Which accounts have slipped out of their ordering cycle, and who last sold to them?
3. Is reseller growth coming from new, reactivated or growing accounts, or being lost?
4. How concentrated and how profitable is the account base?

## 2. Slicers

| Slicer | Behavior on this page |
|---|---|
| Month Ending, Calendar | Standard, synchronized; month-end profile (earliest 2012-12-31) as on Executive Overview |
| Reporting Period | MTD, QTD, YTD, R12M only; default YTD; **not** synchronized with the other pages (Step 36.3.4) |
| Sales Channel | Fixed to Reseller by a page filter; slicer not shown |
| Product Category | Removed from this page |
| Sales Territory | Standard, synchronized. Filters sales and accounts; blanks quota results (§5) |
| Sales Group, Business Type | Local to this page, not synchronized, in the freed slicer positions |

## 3. KPI cards

Net Sales · Gross Margin % · Active Accounts · New Accounts · Quota Attainment % (subtitle: the complete quarters used) · At-Risk Accounts (Overdue + Lapsed at the snapshot, against the same month-end a year earlier).

## 4. Visuals

| Visual | Position (x, y, w, h) | Content |
|---|---|---|
| Sales Rep Scorecard (matrix: Sales Group › Representative) | 24, 354, 900 × 294 | Net Sales, Quota-Eligible Sales, Quota, Attainment %, Variance, quarters met of complete quarters, Accounts Served, Net Sales per Account, Gross Margin % |
| Quarterly Sales vs Quota | 936, 354, 640 × 294 | Trailing 8 quarters to the As Of quarter; the in-progress quarter is marked and has no attainment % |
| Net Sales Bridge by Account Classification | 24, 654, 560 × 278 | PY → New, Reactivated, Growing, Declining, Lost Activity → CY |
| Account Status by Observed Owner | 596, 654, 560 × 278 | Current, Overdue, Lapsed, Inactive accounts per representative |
| Account Value Tiers | 1168, 654, 408 × 278 | Tier A, B, C and No sales: accounts, T12M Net Sales, share, Gross Profit, Margin %, declining count |

Header, status line and KPI geometry follow [report-design-standards.md](../report-design-standards.md).

## 5. Design for the semantic model (implemented in Step 29.3; measure details: metrics.md §10.1)

**Planned tables and relationships** (single-direction, many-to-one, active):

| Model table | Source view | Relationships |
|---|---|---|
| `Dim_Employee` | `vw_Dim_Employee` | → `Fact_Sales` (Employee Key: credited representative), → `Fact_SalesQuota`, → `Fact_ResellerSnapshot` (**Observed Owner** Employee Key) |
| `Fact_SalesQuota` | `vw_Fact_SalesQuota` | `Dim_Date` → on Quota Quarter Start |
| `Fact_ResellerSnapshot` | `vw_Fact_ResellerSnapshot` | `Dim_Customer`, `Dim_SalesTerritory`, `Dim_Employee` →; **no** `Dim_Date` relationship, like the customer snapshot |

`Fact_Sales` needs the new Employee Key column, `Dim_Order` the `Is Reactivation Order` column. Power Query selects columns explicitly, so the current model is unaffected until then.

**Attribution semantics.** `Dim_Employee` filtering `Fact_Sales` means the representative **credited on each sale** (transaction time). The same `Dim_Employee` filtering the snapshot means the **observed owner** as of the snapshot date, inferred from the latest order. Label them differently ("Credited representative", "Observed owner (inferred)"). **Accounts Served** is a distinct count of Customer Key on `Fact_Sales` for the credited representative: it is not additive (210 of 635 accounts were served by more than one representative), so totals are recalculated, never summed. Managers keep their own sales and quota; a Sales Group total is the manager plus reports.

**Quota measures.**
- **Complete quarter:** a quota quarter whose start and end both lie inside the CY or PY window in context (the window never exceeds the effective As Of Date, so a quarter in progress is excluded). Calendar and fiscal quarters coincide.
- **Sales Quota** = sum of quota rows of complete quarters.
- **Quota-Eligible Sales** = Net Sales of exactly those employee-quarter combinations that have a quota row. Sales without a quota stay in Net Sales and are never removed from it.
- **Quota Attainment %** = Quota-Eligible Sales ÷ Sales Quota; **Quota Variance** = Quota-Eligible Sales − Sales Quota. Aggregate numerator and denominator, then divide.
- No complete quarter in the window (for example Daily, WTD, MTD, or QTD before quarter end) → blank with a message.
- **Filter guards:** quota exists only per employee and quarter. When Product, Sales Territory, Reseller/Customer, Business Type, or any order or product attribute filters the context, Quota, Eligible Sales, Attainment and Variance are **blank** with a message. A Sales Channel filter that excludes Reseller blanks them too. Sales Group, representative, date, period and calendar selections are valid. Quota is never allocated.
- **Quarter chart:** an in-progress quarter shows recorded sales against the full-quarter quota, labelled with months elapsed, with no percentage. Q2 and Q3 2011 carry the displaced-posting note (the 2011-07-01 posting, 713K).

**Account bridge (reporting period, CY vs PY).** Population: accounts with a recorded order in the CY or PY window under the current filters. Each account gets exactly one class, tested in this order; its contribution is CY − PY Net Sales (blank treated as 0), so the classes always sum to the Net Sales variance, including zero and negative amounts.

| Order | Class | Test |
|---|---|---|
| 1 | New | First observed order date is on or after the CY window start |
| 2 | Lost Activity | No order in the CY window |
| 3 | Reactivated | The **first order in the CY window** has `Is Reactivation Order` |
| 4 | Growing | CY > PY |
| 5 | Declining | CY < PY |
| 6 | Unchanged | CY = PY |

A reactivated account is never also counted as Growing or Declining. Short windows (MTD) classify quarterly accounts that simply did not order in one window as Growing, New or Lost Activity; the chart is meaningful mainly for YTD and R12M. If the PY window is not valid, the bridge is blank.

**Flow counts:** Active Accounts reuses `Active Resellers`. New = first observed order in the window. Returning = active and first observed before the window (New + Returning = Active). Reactivated = returning accounts whose first order in the window is a reactivation order.

**Snapshot versus reporting period.** Status, Account Trend (trailing 12 months), Value Tier and observed owner come from the snapshot at the effective As Of Date: they ignore Reporting Period, Calendar Type and the calculation items, and are never summed across dates. The bridge and the flow counts follow the reporting window. The two classifications are different by design and use different names; do not mix them in one visual.

## 5a. As built (Step 29.4)

- **Slicers:** Month Ending, Calendar and Sales Territory are synchronized. Reporting Period is local to this page (MTD, QTD, YTD, R12M; Step 36.3.4; new visual ID `e5f1c8a2b9d34706a1c2` since Step 36.3.5, so that state the Service saved for the earlier synchronized slicer cannot apply to it). Sales Group (892) and Business Type (1380; "Not applicable" excluded by a visual filter) are local. Sales Channel is fixed to Reseller by a hidden page filter; Product Category is not on the page. The title is 520 wide and the context card 880 (title longer than 31 characters, design standards §4).
- **KPIs:** Six native cards. Quota Attainment % shows a one-line `Quota Coverage Label` under its reference labels; the full `Quota Notes` are in its tooltip. At-Risk Accounts compares with the same month-end a year earlier (Year earlier, Change colored by `At-Risk Accounts Change Color`; an increase is unfavorable).
- **Scorecard:** explicit current-window measures (`Net Sales CY`, `Sales Quota CY`, `Quota Attainment % CY`, `Quota Variance CY`, `Active Resellers CY`, `Net Sales per Account CY`, `Gross Margin % CY`), no `Calc_Comparison` field or filter. Attainment and variance colored by `Quota Attainment CY Color`; margin by `Profit Value Color`. Quota-Eligible Sales, quarters met and complete quarters are in its tooltip.
- **Quarterly Sales vs Quota:** combo chart, calendar-quarter axis, trailing 8 quarters by the visual filter `Quota Quarter In Trailing Window = 1`; attainment on a secondary percentage axis; fiscal quarter label in the tooltip.
- **Bridge:** native waterfall over `Param_AccountBridge` (Unchanged excluded; it is zero by definition). Native limits: the Prior Year bar is colored as an increase and the end bar is labelled "Total".
- **Value tiers:** table with short headers (Tier, Accounts, Net Sales, Share %, GP, GM %) and explicit column widths; the subtitle states the T12M basis and the tooltip gives the full metric names. Gross Profit and Margin % red for a T12M loss (rules-based on `Account Gross Profit T12M`, same rule as `Profit Value Color`, whose CY basis does not apply to snapshot rows). Declining accounts in the tooltip.
- **Interactions:** the scorecard cross-filters the quarterly chart, bridge, KPIs 1–5, the quota coverage line and the warning indicator. It does not filter the snapshot visuals, where the same employee filter would mean observed owner. Account Status and Value Tiers cross-filter each other. Every other visual filters nothing.
- **Tooltip pages (hidden):** Reseller Comparability Notes, Active Accounts, New Accounts, Quota Attainment, At-Risk Accounts, Rep Scorecard, Quota Quarter, Account Bridge, Value Tier. Net Sales and Gross Margin % reuse the existing tooltips. The Value Tier tooltip (480 × 434) gives the snapshot date and owner method, the tier name, its classification rule, the account counts and the four T12M measures (Step 36.3.5). The scorecard header shows the four drill icons only (Step 36.3.5). The scorecard opens at Sales Group with no representative rows (Step 36.3.6).
- **Reset Filters:** targets the six slicers and five analytical visuals; stores the Business Type, trailing-window and bridge visual filters, and returns the scorecard to Sales Group (Step 36.3.6).

## 6. Limitations

- Ownership is inferred; the source has no account assignment.
- Quota currency and revenue basis are not stated by the source.
- First observed order is not confirmed acquisition (records start 2010-12-29); inactivity is not churn.
- Q4 2013 is never a complete quarter (no December reseller data).
- Reseller Gross Profit is negative in the trailing 12 months; shown as recorded.
- The native waterfall colors the Prior Year bar as an increase and labels the end bar "Total" (current-year Net Sales).
- The Quota Attainment % comparison strip measured 11.3 s on a warm engine while the page rendered ([validation.md](../validation.md) §9.28). Responsiveness was accepted; DAX optimization is deferred.

**Step 36.3.7 (2026-12-15):** subtitles are business questions; the quota, in-progress quarter, bridge and inferred-owner caveats moved to each visual's accessible description (the quota quarter status stays in the tooltip). *Account Value Tiers* uses Grow to fit. The Value Tier tooltip has shorter headers, its definitions in the classification text, Grow to fit tables and a re-laid page, so nothing scrolls or clips ([validation.md](../validation.md) §9.50).
