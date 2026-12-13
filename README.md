# AdventureWorks Power BI Portfolio

## Project Overview

An AI-assisted enterprise business intelligence portfolio built on Microsoft's public AdventureWorks sample data. It is designed to demonstrate senior-level BI development across SQL, semantic modeling, data validation, report design, and source control.

> **Status:** Five analytical report pages are complete and validated: **Executive Overview**, **Product Performance**, **Channel & Territory Performance**, **Customer Analytics** and **Reseller & Sales Force Analytics** (2026-12-13), on a validated SQL reporting layer and semantic model. Order & Fulfillment Analytics was deferred after a feasibility review. Next: **Corporate Branding & Visual Consistency**. Nothing has been published to the Power BI Service.

![Executive Overview report, default view](assets/screenshots/executive-overview.png)

## Business Objectives

- Deliver an **Executive Overview** as the first report, answering: *"Where is the business at today?"*
- Establish a reusable enterprise reporting foundation: one shared semantic model serving multiple purpose-built reports.

Report roadmap (pages of one multi-page report, approved 2026-12-11, revised 2026-12-13):

1. Executive Overview: complete
2. Product Performance: complete
3. Channel & Territory Performance: complete
4. Customer Analytics: complete (2026-12-12)
5. Reseller & Sales Force Analytics: complete (2026-12-13)

Order & Fulfillment Analytics was **deferred** (2026-12-13): profiling showed that due and ship dates are fixed offsets of the order date and freight is a fixed 2.5% of sales, so lead time, on-time shipment, freight economics and backlog would carry no operational information ([data-discovery.md](docs/data-discovery.md) §14). Next: Corporate Branding & Visual Consistency.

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
| 1 | Enterprise Power BI reporting | `AdventureWorksDW2025` | Executive Overview, Product Performance, Channel & Territory, Customer Analytics, Reseller & Sales Force complete; Order & Fulfillment deferred; Corporate Branding & Visual Consistency next |
| 2 | Analytics engineering and ETL | `AdventureWorks2025` | Planned. Potential candidate: Manufacturing & Production Analytics (work orders), subject to independent source discovery |
| 3 | Azure or Microsoft Fabric integration | To be determined | Under consideration |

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

- **AI-assisted, human-directed:** AI tools support development; scope and changes are subject to human review and approval.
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

**Next**

- Corporate Branding & Visual Consistency phase, including the tooltip alignment standard for earlier pages ([report-design-standards.md](docs/report-design-standards.md) §9)

**Deferred**

- Publishing, and live-service connection testing, until deployment
- Quota measure performance review: the Quota Attainment % comparison strip measured 11.3 s ([validation.md](docs/validation.md) §9.28); accepted, optimization deferred
- Order & Fulfillment Analytics: due and ship dates are fixed offsets of the order date, freight is a fixed share of sales, and no order status, shipped quantity or delivery date exists ([data-discovery.md](docs/data-discovery.md) §14)
- Phase 2 candidate: Manufacturing & Production Analytics on `AdventureWorks2025` work orders. Its dates (2022–2025) differ from the warehouse (2010–2014), and independent source discovery is required first. Not started

## Data Source

This project uses Microsoft's AdventureWorks sample databases. See the official [AdventureWorks installation and configuration documentation](https://learn.microsoft.com/en-us/sql/samples/adventureworks-install-configure). The data is fictional sample data and does not represent a real business.
