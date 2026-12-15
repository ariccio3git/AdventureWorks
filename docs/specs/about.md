# About Page Specification

Step 33, About Page & Portfolio Authorship. Design approved 2026-12-13.

**Status: complete (2026-12-13).** PBIR validation passed (0 errors), and manual visual and functional acceptance passed ([validation.md](../validation.md) §9.39). Screenshot: `assets/screenshots/about.png`.

**Step 35.3, portfolio links: complete (2026-12-14).** Manual Desktop validation passed all 16 checks, both destinations were verified, and `about.png` was recaptured with the links ([validation.md](../validation.md) §9.43).

## Purpose

The About page presents the project to hiring managers, technical interviewers, BI and data engineering leaders, and recruiters. It covers the project's purpose, solution architecture, technical capabilities, validation approach, authorship, and the use of AI assistance.

It demonstrates technical depth without making claims the project documentation cannot support. It states no business outcomes, performance improvements, credentials, or professional experience.

## Page

| Setting | Value |
|---|---|
| Display name | About |
| Page ID | `ab0f7e2c4d6a8b1c3e5f` |
| Visibility | Hidden (`visibility = HiddenInViewMode`), last in page order. Not listed in the page navigator; opened from the information button on each analytical page (see Navigation). Executive Overview remains the opening page (`activePageName`) |
| Canvas | 1600 × 940, Fit to Page, background `#F4F6F9` |
| Data | None. No slicers, Reset Filters button, KPI cards, model fields, filters, bookmarks, or visual interactions |
| Objects | 48 native objects: header copies (4), shapes, text boxes and two link buttons. The architecture diagram is fully editable |

## Layout

Positions are x, y, width × height.

| Zone | Position | Content |
|---|---|---|
| Corporate header | Standard (see [report-design-standards.md](../report-design-standards.md) §4) | Band, logo, wordmark, and page navigator (272, 8, 1264 × 32), the same as on the analytical pages. The navigator lists the five analytical pages with none selected. There is no information button on this page |
| Title | 24, 58, 480 × 40 | "About This Report", Segoe UI Semibold 20 pt, primary |
| Byline | 516, 64, 1060 × 28 | Right-aligned, 12 pt, secondary. Occupies the reporting-context zone; there is no Reset button |
| Overview | 24, 104, 1552 × 66 | Two paragraphs, 11 pt |
| Architecture panel | 24, 174, 1552 × 262 | Focal point: four stage boxes (340 × 124, 4 px navy top bar) linked by accent arrows, then two bands (1498 × 32, 4 px accent left bar) |
| Middle cards | x 24 / 546 / 1068, y 448, 508 × 300 | Report Guide · Technical Capabilities · Data Quality & Validation |
| Authorship card | 24, 760, 1030 × 172 | Two columns: author (left), AI-assisted development (right) |
| Attribution card | 1068, 760, 508 × 172 | Data source and disclaimer |
| **Portfolio links** | 40, 892, 308 × 36 (lower left of the authorship card) | Two link buttons (see Portfolio links) |

**Typography.** Card titles: Segoe UI Semibold 13 pt, primary. Body: Segoe UI 10 pt, `#1F2937`. Labels and secondary lines: `#5B6573`.

**Cards.** White rectangle with a 1 px `#E1E5EB` outline, matching the KPI card rectangles.

**Text fit.** Text is sized so it does not scroll. If a box overflows, shorten its secondary text rather than reduce the font.

## Content

**Byline:** Independent portfolio project · Anthony Riccio

**Overview**

> An end-to-end enterprise business intelligence solution built using Microsoft's AdventureWorks sample data warehouse. The project demonstrates SQL reporting architecture, dimensional modeling, reusable semantic modeling, and executive-level analytics across sales, profitability, products, territories, customers, and reseller performance.
>
> All analysis uses a documented historical reporting cutoff of November 30, 2013, with support for fiscal and calendar reporting.

**Solution Architecture**

| Stage | Label | Name | Detail |
|---|---|---|---|
| 1 | SOURCE DATA WAREHOUSE | AdventureWorksDW2025 | Microsoft sample data warehouse on SQL Server 2025. Read-only and never modified. |
| 2 | SQL REPORTING LAYER | AdventureWorks_Reporting | 12 reporting views and configuration tables, deployed from versioned SQL scripts. |
| 3 | SEMANTIC MODEL | AdventureWorks Sales | Shared dimensions and four fact tables, with a calculation group and time intelligence. |
| 4 | ANALYTICAL REPORT | Power BI Report | Five analytical pages with synchronized slicers, authored as code in PBIR format. |

- **Independent validation:** Key measures reconciled to independent SQL on the original warehouse tables, within a five-gate validation framework.
- **Source control & governance:** SQL, model (TMDL) and report (PBIR) definitions versioned in Git; scripted deployment; changes approved before implementation.

**Report Guide**

- **Executive Overview:** headline KPIs against prior year, period performance, monthly trend and sales drivers.
- **Product Performance:** category-to-product performance, top gains and declines, sales versus gross margin.
- **Channel & Territory Performance:** channel comparison, territory hierarchy, regional gains and declines.
- **Customer Analytics:** Internet consumers, new versus returning, recency, frequency and concentration.
- **Reseller & Sales Force Analytics:** quota attainment, account growth bridge, account status and value tiers.
- *Pages open at the latest month end, fiscal year to date.*

**Technical Capabilities**

- **Dimensional modeling:** shared dimensions and four fact tables at different grains: sales transactions, quarterly quota and month-end snapshots.
- **SQL reporting layer:** reusable views and configuration tables built from version-controlled scripts.
- **DAX:** calculation group for current year, prior year and variance; fiscal and calendar time intelligence; field parameters.
- **Configurable business rules:** reporting cutoff, coverage and comparability warnings held as data, not hard-coded.
- **Report engineering:** PBIR authored as code, synchronized slicers, bookmarks and report-page tooltips.
- **Source control:** model, report and SQL changes reviewed and versioned in Git.

**Data Quality & Validation**

- **Source profiling:** grain, keys, relationships and data quality validated before modeling.
- **Five-gate validation framework:** from the SQL reporting layer through to report behavior.
- **Independent reconciliation:** key measures compared with SQL on the original warehouse tables.
- **Comparability warnings:** known source limitations flagged without changing any reported value.
- **Documentation:** limitations, assumptions and exceptions recorded in the repository.
- **Model governance:** dependency audit, technical objects hidden, measures in business display folders.

**Authorship & Development Approach**

> **Anthony Riccio | Business Intelligence Developer**
> Designed and directed the project, including business requirements, solution architecture, data modeling decisions, reporting standards, and functional acceptance testing.
>
> **AI-Assisted Development**
> ChatGPT and Claude Code supported solution planning, technical implementation, documentation, and quality assurance. Development followed a human-directed workflow with source control, independent SQL reconciliation, technical review, and manual validation.

**Data Source & Attribution**

> Built on Microsoft's AdventureWorks sample databases (AdventureWorksDW2025). AdventureWorks is a fictional company; the data does not represent a real business. The logo was created for this portfolio.
>
> Independent portfolio project, not affiliated with, sponsored by or endorsed by Microsoft.

## Portfolio links

Added in Step 35.3 in the area reserved for them. Both are native `actionButton` visuals with a **Web URL** action; no image or external resource.

| Label | Position | Destination |
|---|---|---|
| GitHub Repository | 40, 892, 150 × 36 | `https://github.com/ariccio3git/AdventureWorks` |
| LinkedIn Profile | 198, 892, 150 × 36 | `https://www.linkedin.com/in/ar3works` (supplied by the author) |

**Style.** Segoe UI Semibold 10 pt, accent `#1F6FD1`, 1 px accent outline, white fill; on hover `#F4F6F9` fill with navy `#0B2E59` text; `#E1E5EB` fill when pressed. No icon. The tooltip shows the address, and each button has alt text.

**Deviation from the reserved area.** The height is 36 rather than 32, so the labels are not clipped. The buttons end at y 928, inside the card (932).

**Behavior.** In Desktop, **Ctrl+click** follows a button. The repository has been public since Step 35.5 (2026-12-14), so the repository link opens for signed-out visitors.

## Content decisions (2026-12-13)

- "Five-gate validation framework" is used rather than a claim that every gate closed (decision 2026-12-13; gate status is in [validation.md](../validation.md)).
- Model counts (tables, measures) are not shown, because they would go stale after future model changes.
- Detailed currency and fulfillment limitations stay in the project documentation ([architecture.md](../architecture.md) §14, [data-discovery.md](../data-discovery.md) §14), not on this page.
- Link placeholders are not displayed. Space is reserved instead (links added 2026-12-14, Step 35.3).

## Evidence for claims

| Claim | Source |
|---|---|
| Read-only sources, separate reporting database, scripted deployment | [architecture.md](../architecture.md) §1, §5 |
| 12 reporting views | `sql/reporting/` (12 `vw_` scripts) |
| Shared dimensions, four fact tables at different grains | README (Semantic model); [architecture.md](../architecture.md) §11.3 |
| Calculation group, time intelligence, field parameters | [architecture.md](../architecture.md) §7.5–§7.7, §9.2 |
| Business rules held as configuration data | [architecture.md](../architecture.md) §3 (Business rules) |
| Five gates; independent reconciliation on original warehouse tables | [validation.md](../validation.md) §1–§2 |
| Dependency audit, hidden objects, display folders | [architecture.md](../architecture.md) §11.1–§11.2 |
| Report defaults (latest month end, fiscal YTD) | [report-design-standards.md](../report-design-standards.md) §5 |

## Navigation

Approved design (2026-12-13; [architecture.md](../architecture.md) §11.5):

| Element | Setting |
|---|---|
| About page | Hidden (`HiddenInViewMode`); not a navigator tab |
| Page navigators (all six pages) | 272, 8, 1264 × 32; padding 4; Segoe UI Semibold 10 pt; `pages.showHiddenPages = false` and `pages.showTooltipPages = false`, set explicitly. They list the five analytical pages only |
| Information buttons (five analytical pages) | Native `actionButton`, built-in circled `information` icon, 1544, 8, 32 × 32, at the far right of the white header; navy icon, accent on hover; action **Page navigation** to About (`ab0f7e2c4d6a8b1c3e5f`); tooltip "About" |
| Return path | About keeps the navigator, so viewers can go straight to any analytical page. About has no information button |

**Resolution.** A sixth navigator tab wrapped into two rows with a scrollbar, even at padding 2 and 9 pt. Hiding the page alone did not remove it from the navigator until the `pages` flags were set explicitly ([validation.md](../validation.md) §9.39).

## Acceptance (2026-12-13)

Manual visual and functional acceptance by the report owner passed:
1. About: layout, text fit without scrolling, architecture diagram, typography and branding; reserved link area empty.
2. Navigation on all six pages: five tabs in one row, full labels, no scrollbar.
3. Information buttons open About; About's navigator returns to each analytical page.
4. Executive Overview opens first; the analytical pages are unchanged apart from the header navigation.

## Acceptance (2026-12-14, portfolio links)

Manual validation by the report owner passed all 16 checks:
- Both buttons open the correct GitHub and LinkedIn destinations.
- Report navigation works correctly.
- Button appearance, alignment, spacing and branding are accepted; no further design change is required.

The new `about.png` is 2326 × 1366.

## Maintenance

- **Links:** keep the two addresses current. The report is published to the Power BI Service and to the web (2026-12-15); the Step 36 Service and public checks are recorded in [validation.md](../validation.md) §9.53. Recheck both links and the information buttons if the report is republished.
- **Accuracy:** update the page if the pages, the architecture, or the validation approach changes.
