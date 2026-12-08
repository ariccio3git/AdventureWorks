# AdventureWorks Power BI Portfolio

## Project Overview

An AI-assisted enterprise business intelligence portfolio built on Microsoft's public AdventureWorks sample data. It is designed to demonstrate senior-level BI development across SQL, semantic modeling, data validation, report design, and source control.

> **Status:** Early development. Requirements and technical architecture are approved; implementation has not started and no reports have been published yet.

## Business Objectives

- Deliver an **Executive Overview** as the first report, answering: *"Where is the business at today?"*
- Establish a reusable enterprise reporting foundation: one shared semantic model serving multiple purpose-built reports.

Planned report sequence, with Executive Overview the only current priority:

1. Executive Overview
2. Internet Sales Performance
3. Reseller Sales Performance
4. Customer Analytics
5. Product Performance
6. Channel & Territory Performance

Because AdventureWorks contains historical sample data, "today" is defined by a documented, approved As Of Date (2013-11-30) rather than the calendar date. Executive reporting is selected by month end; daily date selection is planned for internet sales.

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
| 1 | Enterprise Power BI reporting | `AdventureWorksDW2025` | In progress |
| 2 | Analytics engineering and ETL | `AdventureWorks2025` | Planned |
| 3 | Azure or Microsoft Fabric integration | To be determined | Under consideration |

## Repository Structure

| Folder | Intended contents |
|---|---|
| `assets/` | Images and report design resources |
| `docs/` | Architecture, data discovery, metric definitions, validation, and report specifications |
| `powerbi/` | Power BI projects (PBIP) |
| `sql/` | Reporting-layer scripts: `deployment/`, `reporting/` (views), `config/` (configuration tables), `validation/` (tests) |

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

**Next**

- SQL reporting layer (`AdventureWorks_Reporting`), after separate authorization

**Planned**

- Shared semantic model for Phase 1, validated against independent SQL
- Executive Overview report

## Data Source

This project uses Microsoft's AdventureWorks sample databases. See the official [AdventureWorks installation and configuration documentation](https://learn.microsoft.com/en-us/sql/samples/adventureworks-install-configure). The data is fictional sample data and does not represent a real business.
