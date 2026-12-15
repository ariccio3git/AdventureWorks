# AdventureWorks Sales Analytics: SQL Server and Power BI

A sales, profitability, customer and sales-force analytics solution built end to end: a SQL reporting layer, a shared Power BI semantic model and a five-page report, with key measures reconciled to independent SQL.

### [Explore the Interactive Power BI Report](https://app.powerbi.com/view?r=eyJrIjoiNzc2ZTVkZTMtZDI4OC00ZmZhLWJmNmYtNjRlMTY5ZjUyY2ZlIiwidCI6IjBlYjM1ODE2LWZiZTItNGEzYy1iNjlkLTMwNTkwZjYxMDk1YiJ9)

The report is live on Power BI's public web hosting. **No Microsoft sign-in or account is required.** Use the slicers, page navigator, tooltips and drill icons to explore it. The data is a static snapshot of the AdventureWorks sample warehouse, with a fixed historical reporting date of November 30, 2013.

## Project Overview

**The business problem.** A sales organization that sells both online to consumers and through resellers needs one consistent answer to *"Where is the business at today?"*, and a way to follow that answer into products, regions, customers and sales representatives.

**Analytical objectives**

- Compare current performance with the prior year on aligned, like-for-like periods.
- Explain what is driving sales and profit by product, channel and territory.
- Separate new from returning customers without using information from the future.
- Track reseller accounts and sales quota attainment.
- Say when a comparison may be misleading, without changing the recorded numbers.

**Intended users:** executives, product, channel and territory managers, customer analysts, and reseller sales leaders.

| At a glance | |
|---|---|
| Data | Microsoft AdventureWorks sample warehouse (fictional company) |
| Scope | Five analytical report pages on one shared semantic model |
| Stack | SQL Server 2025, T-SQL, Power BI (PBIP, TMDL, PBIR), DAX, Power Query, Git |
| Reporting date | November 30, 2013, a documented historical cutoff |
| Live report | [Interactive Power BI report](https://app.powerbi.com/view?r=eyJrIjoiNzc2ZTVkZTMtZDI4OC00ZmZhLWJmNmYtNjRlMTY5ZjUyY2ZlIiwidCI6IjBlYjM1ODE2LWZiZTItNGEzYy1iNjlkLTMwNTkwZjYxMDk1YiJ9), published to the web on December 15, 2026; no sign-in required |
| Status | Report complete and validated. Source code and documentation publicly released on GitHub (December 14, 2026). Published to the Power BI Service and to the web (December 15, 2026); anonymous public access checks passed 16 of 16. **Portfolio launched December 15, 2026**; the project is complete, with optional technical debt deferred |

This applies enterprise-style BI architecture to sample data. It is a portfolio project, not a production deployment.

![Executive Overview page with six KPI cards, a reporting-period comparison table, a monthly current versus prior year trend, and Net Sales by channel, product category and territory](assets/screenshots/executive-overview.png)

## Report Showcase

Pages open at the latest month end, fiscal year to date.

### Executive Overview (shown above)

**Where is the business today?** Six headline KPIs against the prior year, performance across six reporting periods (Daily to rolling 12 months), a selectable trend, and sales by channel, category and territory.

### Product Performance

**What are we selling, what is driving growth, and how profitable is it?** A category-to-product matrix, the largest sales gains and declines, sales versus gross margin, and the top and bottom products by gross profit.

![Product Performance page with product KPI cards, a category to product matrix, monthly trend, top gains and declines, a sales versus gross margin scatter chart, and top and bottom products by gross profit](assets/screenshots/product-performance.png)

### Channel & Territory Performance

**Where do sales come from, and how profitable is each channel and region?** Internet versus Reseller economics, a territory hierarchy, and regional gains and declines.

![Channel and Territory Performance page with channel KPI cards, a channel comparison table, monthly trend, sales territory hierarchy and regional gains and declines](assets/screenshots/channel-territory-performance.png)

### Customer Analytics

**Who is buying, do they come back, and how concentrated is customer value?** For Internet consumers: new versus returning customers, purchase frequency, a recency-by-frequency matrix, value concentration by decile and territory performance.

![Customer Analytics page with consumer KPI cards, monthly new versus returning customers, customer purchase frequency, a recency by frequency heatmap, value concentration and territory performance](assets/screenshots/customer-analytics.png)

### Reseller & Sales Force Analytics

**Who is on quota, which accounts have slipped, and where is reseller growth coming from?** A representative scorecard, quarterly sales against quota, a sales bridge by account classification, account status by observed owner and value tiers.

![Reseller and Sales Force Analytics page with reseller KPI cards, a sales representative scorecard, quarterly sales versus quota, a Net Sales bridge, account status by observed owner and account value tiers](assets/screenshots/reseller-sales-force-analytics.png)

### About page (informational)

A hidden page, opened from the information button in each page header, that summarizes the architecture, validation approach and authorship, with links to the GitHub repository and the author's LinkedIn profile.

![About page with project overview, architecture diagram, report guide, technical capabilities, validation approach, authorship, GitHub and LinkedIn links and data attribution](assets/screenshots/about.png)

## Solution Architecture

```mermaid
flowchart LR
    DW[("AdventureWorksDW2025<br/>source warehouse, read-only")]
    subgraph RPT["AdventureWorks_Reporting (SQL Server)"]
        CFG["config tables<br/>cutoff, rules, thresholds, metrics"]
        V["reporting views<br/>facts, dimensions, snapshots"]
        CFG --> V
    end
    SM["Power BI semantic model<br/>AdventureWorks Sales (Import)"]
    R["Power BI report<br/>five analytical pages"]
    ORA["Independent validation SQL"]

    DW --> V
    V --> SM
    CFG --> SM
    SM --> R
    DW --> ORA
    ORA -. reconciled against .-> SM
```

| Layer | Responsibility |
|---|---|
| Source warehouse | Unchanged system of record; also the reference for reconciliation |
| SQL reporting layer | 12 views for conformed facts, dimensions and month-end snapshots; configuration tables that hold reporting policy as data |
| Semantic model | Relationships, measures, time intelligence, comparisons and warnings, shared by every page |
| Report | Page design, navigation, slicers, bookmarks and tooltips |

Reusable transformations live in SQL, Power Query is kept to ingestion and light shaping, and DAX handles query-time logic. All database objects are created by version-controlled scripts.

**Publication.** The report is hosted in the Power BI Service as a static, imported-data snapshot and shared with Power BI's Publish to web. The reporting date is fixed in configuration, so the published data does not change and no scheduled refresh is required. Publish to web makes the report visible to anyone with the link. The repository holds the source files, not the published copy.

Read more: [technical architecture](docs/architecture.md) · [SQL deployment runbook](sql/deployment/README.md)

## Semantic Model

![Model view of the AdventureWorks Sales semantic model with four fact tables related to shared dimensions, and disconnected parameter, configuration and measure tables grouped to the right](assets/screenshots/enterprise-model.png)

*The Model View image shows 32 of the 33 tables: it predates the calculated parameter table `Param_PurchaseFrequency` (Customer Purchase Frequency chart and matrix groups). Counts below are from the model files.*

| Tables | Measures | Columns | Relationships | Hierarchies | Calculation items |
|---:|---:|---:|---:|---:|---:|
| 33 | 248 | 197 | 14 | 5 | 23 |

| Fact table | Grain |
|---|---|
| `Fact_Sales` | Sales order line, Internet and Reseller combined |
| `Fact_SalesQuota` | Sales employee × quota quarter |
| `Fact_CustomerSnapshot` | Internet consumer × month end |
| `Fact_ResellerSnapshot` | Reseller × month end |

**Modeling decisions**

- **A star schema with shared dimensions.** Date, customer, product, channel, territory, order and employee dimensions filter the facts. All relationships are many-to-one, single-direction and active, with no bidirectional or fact-to-fact paths.
- **Channel and customer type stay separate.** *How* an order was placed and *who* bought it coincide in this data but are different business concepts.
- **Snapshots are deliberately not related to the date table.** Measures select a single snapshot date, so point-in-time values can never be summed across months.
- **One calculation group, `Calc_Comparison`,** provides current year, prior year, variance, trend and status logic.
- **Six native field parameters** let readers switch metrics without duplicate visuals.
- **Business rules are data.** The reporting cutoff, coverage boundaries, warning rules and metric metadata are imported from configuration tables.

Metric definitions: [metrics.md](docs/metrics.md)

## Engineering Highlights

- **Repeatable SQL deployment.** Scripts verify the target database and contain no `DROP`, `TRUNCATE`, `DELETE` or `MERGE`. The database, schemas and tables are created only if absent, and the seed script stops on conflicting configuration instead of overwriting it. Deployment does change existing objects: views are deployed with `CREATE OR ALTER`, which replaces their definitions, and migration scripts `UPDATE` configuration rows (one also adds a column). Run the preflight inventory first. A repeat deployment added no configuration rows. ([runbook](sql/deployment/README.md), [evidence](docs/validation.md))
- **Keys that fail loudly.** Type-qualified customer and order keys are computed deterministically in SQL. A malformed order number raises a conversion error rather than becoming a silent `NULL` or a wrong key. ([identifier strategy](docs/architecture.md))
- **One reporting date.** A single approved cutoff, stored in configuration, drives the default date for every measure. No `TODAY()` or `GETDATE()`, and changing the cutoff needs a data refresh, not a measure edit. ([reporting date](docs/metrics.md))
- **Catalog-driven comparisons.** The calculation group transforms only measures registered in a metric catalog (matched with `SELECTEDMEASURENAME()`), so helper and text measures pass through unchanged and ordinary metrics do not need their own prior-year copy. ([DAX architecture](docs/architecture.md))
- **Point-in-time customer and reseller lifecycles.** SQL window functions build month-end snapshots (status, recency, frequency, value tier) from orders dated on or before each snapshot, preventing future information from leaking into history. ([customer and reseller metrics](docs/metrics.md))
- **Guarded numbers.** Comparability warnings flag suspected posting displacement, coverage limits and composition changes without altering values. Quota measures return blank under filters that quota data cannot support, such as product or territory. ([comparability](docs/metrics.md))
- **Aligned time intelligence.** Fiscal and calendar periods use 364-day alignment for daily and weekly views and leap-safe month-end alignment for longer ones. ([period rules](docs/metrics.md))

## Data Quality & Validation

Validation follows five gates: SQL reporting layer, core model, time intelligence, comparability, and trends and presentation ([framework](docs/validation.md)). Its central rule is **independence**: expected values are computed from the original warehouse tables, not from the reporting views they are meant to check. Report pages then went through manual acceptance testing, with defects and accepted limitations recorded.

Selected results, each from its own suite:

| Check | Result | Evidence |
|---|---|---|
| Time intelligence: six primary KPIs across periods, dates, calendar types, channels and filter contexts, DAX against SQL | 31,008 cells compared (25,106 non-blank), 0 mismatches | [reconciliation output](sql/validation/results/g3_reconciliation_2026-12-09.txt) |
| Customer measures against an independent SQL oracle | 892 of 892 matched | [check output](sql/validation/results/101_customer_model_checks_2026-12-12.txt) |
| Reseller sales bridge, FY2014 year to date | Prior year 10,682,705 plus account classes equals current year 14,375,515; each class matches the oracle | [validation record](docs/validation.md) |

These results cover the stated scopes only. Scripts are in [sql/validation/](sql/validation/) and [dax/validation/](dax/validation/); dated outputs are in [sql/validation/results/](sql/validation/results/).

## Development Approach & Governance

- **Source controlled.** SQL, DAX tests, model definitions (TMDL) and report definitions (PBIR) are text files in Git, so changes can be reviewed line by line.
- **Incremental checkpoints.** Work moved through defined scopes, each approved before implementation and validated before acceptance.
- **Controlled change.** Source databases are read-only, database changes are explicit scripts, and report saves are checked for unintended changes.
- **Documented AI governance.** [CLAUDE.md](CLAUDE.md) holds the project instructions given to Claude Code: approval gates, source database safety, Git discipline and validation requirements for AI-assisted work.

**Authorship.** Anthony Riccio designed and directed the project, including business requirements, solution architecture, data modeling decisions, reporting standards and functional acceptance testing.

[GitHub repository](https://github.com/ariccio3git/AdventureWorks) · [LinkedIn profile](https://www.linkedin.com/in/ar3works)

**AI-assisted development.** ChatGPT and Claude Code supported solution planning, technical implementation, documentation and quality assurance within a human-directed workflow, with scope and changes subject to human review and approval.

## Repository & Technical Documentation

```
assets/     Theme, branding and screenshots
dax/        DAX validation queries and runners
docs/       Architecture, metrics, discovery, validation and page specifications
powerbi/    PBIP project: semantic model and report
sql/        deployment/, reporting/ (views), config/, validation/, discovery/
```

> The Power BI project is named **Executive Overview** because that was its first page. It now holds the whole multi-page report; the semantic model is **AdventureWorks Sales**.

| Document | What you will find |
|---|---|
| [Architecture](docs/architecture.md) | Data flow, model design, DAX architecture and decisions |
| [Metric definitions](docs/metrics.md) | Business rules, calendar, periods, variance and comparability |
| [Data discovery](docs/data-discovery.md) | Source profiling and data quality findings |
| [Validation](docs/validation.md) | Test framework, results and accepted exceptions |
| [Report design standards](docs/report-design-standards.md) | Theme, layout and interaction rules |
| Page specifications | [Executive Overview](docs/specs/executive-overview.md), [Product](docs/specs/product-performance.md), [Channel & Territory](docs/specs/channel-territory-performance.md), [Customer](docs/specs/customer-analytics.md), [Reseller & Sales Force](docs/specs/reseller-sales-force.md), [About](docs/specs/about.md) |
| [Deployment runbook](sql/deployment/README.md) | SQL script order and safety properties |

### Run locally

**Prerequisites**

- SQL Server 2025 with Windows Authentication and permission to create a database
- Microsoft's `AdventureWorksDW2025` sample database, restored ([installation guide](https://learn.microsoft.com/en-us/sql/samples/adventureworks-install-configure))
- `sqlcmd`
- Power BI Desktop with PBIP support (developed with version 2.160.1233.0)

**Steps**

1. From the repository root, deploy the reporting database (creates `AdventureWorks_Reporting`):

   ```powershell
   sqlcmd -S localhost -E -C -b -I -i sql/deployment/deploy_all.sql
   ```

2. Open `powerbi/Executive Overview.pbip` in Power BI Desktop.
3. The model parameters `Server` and `Database` default to `localhost` and `AdventureWorks_Reporting`. For a different server, change `Server` under **Transform data > Edit parameters**.
4. Refresh the model. Data is not stored in the repository.

Read the [runbook](sql/deployment/README.md) before deploying. The deployment was run and validated on the author's local instance; the steps above have **not** been independently tested on a clean machine.

## Limitations & Roadmap

**Limitations**

- The data is fictional sample data; findings describe no real business.
- Reporting stops at November 30, 2013. The fiscal year runs July to June and is named for its ending year.
- The source currency is unconfirmed, so amounts carry no currency symbol.
- Source completeness cannot be verified.
- Gross profit is based on standard cost, not accounting profit.
- Some comparisons carry warnings: reseller orders post on very few dates each month, four 2011 reseller postings appear displaced, and Internet order composition changes from December 2012.
- "First observed purchase" is not confirmed acquisition, account ownership is inferred from the latest order, and the quota currency and basis are not stated by the source.
- The quota attainment comparison has a known slow query (11.3 seconds), accepted for now.
- Order fulfillment analysis was deferred: due and ship dates are fixed offsets of the order date and freight is a fixed share of sales, so they carry no operational information.
- The published report is a static snapshot: it does not refresh, and no scheduled refresh is configured or needed. Publish to web is public by design, so row-level security does not apply.
- Not implemented: row-level security, incremental refresh, scheduled refresh and CI/CD.

**Possible future work** (not built): analytics engineering and ETL on the transactional `AdventureWorks2025` database, exploration of Azure or Microsoft Fabric integration, and performance optimization.

## License & Attribution

Built on Microsoft's AdventureWorks sample databases. AdventureWorks is a fictional company, and the project logo was created for this portfolio. This is an independent project, not affiliated with, sponsored by or endorsed by Microsoft.

**Original project work** (SQL, DAX tests, model and report definitions, scripts, documentation, custom theme, logo and screenshots) is released under the [MIT License](LICENSE), Copyright (c) 2026 Anthony Riccio.

**Third-party material keeps its own terms.** The license above grants no rights to it:

- **AdventureWorks sample databases (Microsoft).** Not included in this repository; obtain them through Microsoft's [installation guide](https://learn.microsoft.com/en-us/sql/samples/adventureworks-install-configure). Microsoft states that its [SQL Server samples](https://learn.microsoft.com/en-us/sql/samples/sql-samples-where-are/) and templates are licensed under the MIT License; see the [sample repository](https://github.com/microsoft/sql-server-samples) and its [license notice](https://github.com/microsoft/sql-server-samples/blob/master/license.txt), Copyright (c) Microsoft Corporation. Names and values from the sample data appear in screenshots and validation outputs.
- **Power BI base theme (Microsoft).** `Fluent2-CY26SU10.json`, under the report's `StaticResources/SharedResources/BaseThemes/`, is added by Power BI Desktop. Its redistribution terms have not been verified.
- **Trademarks.** Microsoft, Power BI, SQL Server and other product names belong to their respective owners. No trademark rights are granted.
