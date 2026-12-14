# AdventureWorks Power BI Portfolio

## Project Overview

An AI-assisted enterprise business intelligence portfolio built on Microsoft's public AdventureWorks sample data. It is designed to demonstrate senior-level BI development across SQL, semantic modeling, data validation, report design, and source control.

> **Status:** Five analytical report pages are complete and validated: **Executive Overview**, **Product Performance**, **Channel & Territory Performance**, **Customer Analytics** and **Reseller & Sales Force Analytics** (2026-12-13), on a validated SQL reporting layer and semantic model. **Corporate Branding & Visual Consistency is complete** (2026-12-13): all five pages share the AdventureWorks corporate header and navigation. Order & Fulfillment Analytics was deferred after a feasibility review. **Semantic Model Organization & Governance is complete** (Step 32, 2026-12-13). **About Page & Portfolio Authorship is complete** (Step 33, 2026-12-13): a hidden About page, opened from an information button in each page header, presents the project, its architecture and its authorship. Next: **Final Portfolio Documentation** (Step 34). Nothing has been published to the Power BI Service.

### Report pages

Default view of each page: Month Ending *Latest* (As Of Date 2013-11-30), Fiscal year to date, approved default slicers.

**Executive Overview:** headline KPIs against prior year, performance by reporting period, monthly trend, and sales by channel, product category and territory.

![Executive Overview page: six KPI cards, reporting-period table, monthly current-year versus prior-year trend, and Net Sales by channel, product category and sales territory](assets/screenshots/executive-overview.png)

**Product Performance:** category, subcategory and product performance, top gains and declines, sales versus gross margin, and the top and bottom products by gross profit.

![Product Performance page: product KPI cards, category-to-product matrix, monthly trend, top gains and declines, sales versus gross margin scatter, and top and bottom five products by gross profit](assets/screenshots/product-performance.png)

**Channel & Territory Performance:** channel comparison, territory hierarchy, regional sales and regional gains and declines.

![Channel & Territory Performance page: channel KPI cards, Net Sales by channel, channel performance table, monthly trend, sales territory hierarchy, Net Sales by region, and top regional gains and declines](assets/screenshots/channel-territory-performance.png)

**Customer Analytics:** Internet consumers: new versus returning customers, customer mix by first purchase year, recency by frequency, concentration and territory performance.

![Customer Analytics page: consumer KPI cards, monthly new versus returning customers, customer mix by first purchase year, recency-by-frequency heatmap, customer concentration and customer territory performance](assets/screenshots/customer-analytics.png)

**Reseller & Sales Force Analytics:** sales representative scorecard against quota, quarterly sales versus quota, account growth bridge, account status and account value tiers.

![Reseller & Sales Force Analytics page: reseller KPI cards, sales representative scorecard, quarterly sales versus quota, Net Sales growth bridge, account status by observed owner and account value tiers](assets/screenshots/reseller-sales-force-analytics.png)

**About:** project overview, solution architecture diagram, report guide, technical capabilities, validation approach, authorship and AI-assisted development, and data attribution. A hidden informational page, opened from the information button at the far right of each analytical page's header.

![About page: project overview, a four-stage solution architecture diagram from AdventureWorksDW2025 to the Power BI report, report guide, technical capabilities, data quality and validation, authorship and AI-assisted development, and data source attribution](assets/screenshots/about.png)

**Semantic model:** one shared star-schema model `AdventureWorks Sales`, with four fact tables at different grains (sales transactions, quarterly quota, and customer and reseller month-end snapshots), shared dimensions, and disconnected calculation group, configuration and parameter tables. Technical fields are hidden.

![Model View of the AdventureWorks Sales semantic model: Fact_Sales, Fact_SalesQuota, Fact_CustomerSnapshot and Fact_ResellerSnapshot related to the shared date, channel, product, order, employee, customer and sales territory dimensions, with the measures, calculation group, configuration and parameter tables grouped on the right](assets/screenshots/enterprise-model.png)

## Business Objectives

- Deliver an **Executive Overview** as the first report, answering: *"Where is the business at today?"*
- Establish a reusable enterprise reporting foundation: one shared semantic model serving multiple purpose-built reports.

Report roadmap (pages of one multi-page report, approved 2026-12-11, revised 2026-12-13):

1. Executive Overview: complete
2. Product Performance: complete
3. Channel & Territory Performance: complete
4. Customer Analytics: complete (2026-12-12)
5. Reseller & Sales Force Analytics: complete (2026-12-13)

Order & Fulfillment Analytics was **deferred** (2026-12-13): profiling showed that due and ship dates are fixed offsets of the order date and freight is a fixed 2.5% of sales, so lead time, on-time shipment, freight economics and backlog would carry no operational information ([data-discovery.md](docs/data-discovery.md) §14). Corporate Branding & Visual Consistency and Semantic Model Organization & Governance are complete (2026-12-13). Next: About Page & Portfolio Authorship.

Standalone Internet Sales Performance and Reseller Sales Performance pages were eliminated because they overlapped the pages above.

Because AdventureWorks contains historical sample data, "today" is defined by a documented, approved As Of Date (2013-11-30) rather than the calendar date. Reporting dates are selected by month end.

## Technology Stack

| Area | Tools |
|---|---|
| Database | SQL Server 2025, SQL Server Management Studio |
| BI and modeling | Power BI Desktop, SQL, Power Query, DAX |
| Project formats | PBIP, TMDL, PBIR |
| Development | VS Code, Claude Code, Microsoft Power BI authoring tools |
| Source control | Git, GitHub |

## Project Roadmap

| Phase | Scope | Source | Status |
|---|---|---|---|
| 1 | Enterprise Power BI reporting | `AdventureWorksDW2025` | Executive Overview, Product Performance, Channel & Territory, Customer Analytics, Reseller & Sales Force complete; Order & Fulfillment deferred; Corporate Branding & Visual Consistency and Semantic Model Organization & Governance and About Page & Portfolio Authorship complete; Final Portfolio Documentation next |
| 2 | Analytics engineering and ETL | `AdventureWorks2025` | Planned. Potential candidate: Manufacturing & Production Analytics (work orders), subject to independent source discovery |
| 3 | Azure or Microsoft Fabric integration | To be determined | Under consideration |

Phase 1 steps after Corporate Branding & Visual Consistency (Step 31):

| Step | Milestone | Status |
|---|---|---|
| 32 | Semantic Model Organization & Governance | Complete (2026-12-13) |
| 33 | About Page & Portfolio Authorship | Complete (2026-12-13) |
| 34 | Final Portfolio Documentation | Next, not started |
| 35 | Public GitHub Repository Preparation | Planned |
| 36 | Power BI Service Publication | Planned |
| 37 | Performance Optimization & Technical Debt | Planned |

Phase 2 Manufacturing & Production Analytics remains a deferred candidate.

## Repository Structure

| Folder | Intended contents |
|---|---|
| `assets/` | Images and report design resources |
| `dax/` | `validation/`: read-only DAX queries that validate the semantic model (row counts, keys, measure reconciliation, non-additive counts). They pair with the SQL reconciliation scripts in `sql/validation/` |
| `docs/` | Architecture, data discovery, metric definitions, validation, and report specifications |
| `powerbi/` | Power BI project (PBIP): the `AdventureWorks Sales` semantic model and the `Executive Overview` report |
| `sql/` | Reporting-layer scripts: `deployment/`, `reporting/` (views), `config/` (configuration tables), `validation/` (tests), `discovery/` (read-only source profiling) |

Folders will appear in the repository as content is added.

## Development Approach

- **AI-assisted, human-directed:** Anthony Riccio designed and directed the project, including business requirements, solution architecture, data modeling decisions, reporting standards and functional acceptance testing. ChatGPT and Claude Code supported solution planning, technical implementation, documentation and quality assurance; scope and changes are subject to human review and approval ([About page](docs/specs/about.md)).
- **Requirements-driven:** Business questions shape the architecture and report design.
- **Source controlled:** Text-based Power BI formats make model and report changes reviewable.
- **Independently validated:** Source data quality is checked, and key measures are reconciled to separate SQL results.
- **Reusable:** Semantic models are built to serve more than one report.
- **Consistent:** Reports follow a common enterprise design standard.

## Project Status

**Completed**

- Development environment established
- Both sample databases restored and validated
- Repository and development instructions established
- [Source data discovery](docs/data-discovery.md)
- Business requirements for the [Executive Overview](docs/specs/executive-overview.md) and its [metric definitions](docs/metrics.md)
- [Technical architecture](docs/architecture.md): SQL reporting layer, star-schema semantic model, time intelligence and comparability design
- [Validation framework](docs/validation.md)
- SQL reporting layer (`AdventureWorks_Reporting`), validated at gate G1
- Core semantic model `AdventureWorks Sales` with base measures, validated at gate G2 (results and limitations in [validation.md](docs/validation.md) §9.2)
- Reporting date, time intelligence, comparability warnings, historical trends and KPI selectors (milestones 3–5)
- Executive Overview report and acceptance testing (milestone 6; results and accepted limitations in [validation.md](docs/validation.md) §9.10–§9.11)
- [Product Performance](docs/specs/product-performance.md) and [Channel & Territory Performance](docs/specs/channel-territory-performance.md) pages (milestones 7–8; [validation.md](docs/validation.md) §9.12–§9.19)
- [Customer Analytics](docs/specs/customer-analytics.md) page for Internet consumers: customer SQL foundation, month-end snapshot, flow and snapshot measures reconciled to the original warehouse (milestone 9; [validation.md](docs/validation.md) §9.20–§9.25)
- [Reseller & Sales Force Analytics](docs/specs/reseller-sales-force.md) page for reseller accounts and the sales force: quota attainment by credited representative, account growth bridge, observed-owner account status and value tiers; SQL foundation, model measures reconciled to the original warehouse, and manual validation (Steps 29.1–29.5; [validation.md](docs/validation.md) §9.26–§9.30)
- [Order & Fulfillment feasibility review](docs/data-discovery.md) (§14): source profiling, metric suitability assessment and an evidence-based decision to defer the page (Steps 30.1–30.2)
- Corporate Branding & Visual Consistency (Step 31): AdventureWorks logo, corporate header and native page navigation on all five pages; smoothed trends, conditional colours on totals and aligned tooltips; final visual validation 10 of 10 checks passed; five portfolio screenshots ([report-design-standards.md](docs/report-design-standards.md), [validation.md](docs/validation.md) §9.31–§9.33)
- Semantic Model Organization & Governance (Step 32):
  - a Measure Killer audit and dependency review, after which every model object was kept;
  - technical tables and measures hidden, and visible measures organized in business display folders;
  - one Model View layout, kept under version control;
  - the Filters pane hidden from report viewers, with all 75 authored filters unchanged;
  - final manual validation passed 7 of 7 checks.

  See [architecture.md](docs/architecture.md) §11 and [validation.md](docs/validation.md) §9.34–§9.38.
- [About Page & Portfolio Authorship](docs/specs/about.md) (Step 33): a hidden About page with the project overview, an editable architecture diagram, report guide, technical capabilities, validation approach, authorship, AI-assisted development and data attribution. The page navigators list the five analytical pages, with hidden and tooltip pages explicitly excluded, and each analytical page has an information button to About. Manual acceptance passed; no semantic model, SQL or analytical visual changed ([architecture.md](docs/architecture.md) §11.5, [validation.md](docs/validation.md) §9.39)

**Next**

- Step 34, Final Portfolio Documentation ([architecture.md](docs/architecture.md) §12)

**Release follow-up**

- Add verified GitHub and LinkedIn links to the About page's reserved area before public release (Step 35)
- Replace the five analytical page screenshots, which predate the Step 33 header change (Step 34)
- Verify in the Power BI Service that the information buttons open the hidden About page (Step 36)
- Verify in Service reading view that the Filters pane is hidden (Step 36)

**Deferred**

- Publishing, and live-service connection testing, until deployment (Step 36; see Release follow-up)
- Quota measure performance review: the Quota Attainment % comparison strip measured 11.3 s ([validation.md](docs/validation.md) §9.28); accepted, optimization deferred
- Order & Fulfillment Analytics: due and ship dates are fixed offsets of the order date, freight is a fixed share of sales, and no order status, shipped quantity or delivery date exists ([data-discovery.md](docs/data-discovery.md) §14)
- Phase 2 candidate: Manufacturing & Production Analytics on `AdventureWorks2025` work orders. Its dates (2022–2025) differ from the warehouse (2010–2014), and independent source discovery is required first. Not started

## Data Source

This project uses Microsoft's AdventureWorks sample databases. See the official [AdventureWorks installation and configuration documentation](https://learn.microsoft.com/en-us/sql/samples/adventureworks-install-configure). The data is fictional sample data and does not represent a real business.
