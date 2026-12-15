# Phase 1 Technical Architecture

**Status (2026-12-13):** architecture approved and implemented on a local SQL Server and Power BI Desktop. The solution is a SQL reporting layer (`AdventureWorks_Reporting`), the `AdventureWorks Sales` semantic model and one multi-page report with five analytical pages and a hidden About page. It has not been published to the Power BI Service. The source repository has been public on GitHub since 2026-12-14 (Step 35.5). Order & Fulfillment Analytics is deferred (§2).

Gate and acceptance status: [validation.md](validation.md). Deployment: [sql/deployment/README.md](../sql/deployment/README.md). Implementation history and remaining roadmap: §12. Dated milestone paragraphs record the state at that time, including counts.

**Where things live**

| Topic | Document |
|---|---|
| Source structure, data quality, evidence and SQL | [data-discovery.md](data-discovery.md) (§ references marked "discovery" point there) |
| Metric definitions, calendar, dates, periods, variance and comparability **business rules** | [metrics.md](metrics.md) |
| Page behavior | [specs/executive-overview.md](specs/executive-overview.md), [specs/product-performance.md](specs/product-performance.md), [specs/channel-territory-performance.md](specs/channel-territory-performance.md), [specs/customer-analytics.md](specs/customer-analytics.md), [specs/reseller-sales-force.md](specs/reseller-sales-force.md) |
| Shared report presentation standards | [report-design-standards.md](report-design-standards.md) |
| Validation framework, tests and results | [validation.md](validation.md) |
| Technical architecture and implementation roadmap | This document |

Where an older statement in the discovery document differs from this document, [metrics.md](metrics.md) or the report specification, the newer documents govern.

**Labels:** **Approved** (default for unlabeled content) · **[V]** verified source evidence · **[Pending]** approved design awaiting implementation validation · **[Deferred]** future requirement · **[Open]** unresolved decision.

## 1. Data sources

| Decision | Rationale |
|---|---|
| `AdventureWorksDW2025` is the Phase 1 reporting source | Dimensional structure with consistent core sales data (discovery §7) |
| `AdventureWorks2025` is reserved for Phase 2 analytics engineering and ETL | Keeps Phase 1 focused on reporting. Date alignment between the two is not assumed |
| Both original databases are preserved unchanged | They are the reference for reconciliation |
| Reporting transformations live in a separate `AdventureWorks_Reporting` database | No objects in either source database. **Creating it requires separate authorization** |

## 2. Scope

**In scope:** sales and standard-cost profitability, orders and units, customers (consumers and resellers), products and categories, sales channels, sales territories, historical and prior-year performance, and sales employees with their quotas (brought into scope 2026-12-12 for Reseller & Sales Force: reseller representatives only, quotas by quarter, to Q4 2013 with the last quarter incomplete).

| Deferred | Supporting limitation |
|---|---|
| Finance and budgets | Budget ends November 2011; revenue accounts do not match sales in a plain sum (discovery §9) |
| Inventory | Negative balances and carried-forward values (discovery §7) |
| Order fulfillment: lead time, on-time shipment, freight economics, backlog (deferred 2026-12-13) | Due and ship dates are fixed offsets of the order date, freight is a fixed 2.5% of sales, and no order status, shipped quantity or delivery date exists (discovery §14) |
| Manufacturing & Production Analytics | **Potential Phase 2 candidate** on `AdventureWorks2025` work orders, which show genuine cycle-time and lateness variation. OLTP dates run 2022–2025, unlike the warehouse's 2010–2014; independent source discovery is required first (discovery §14.4). Not started |

## 3. Solution overview

```
AdventureWorksDW2025 (read-only)
        │  three-part-name SELECTs only
        ▼
AdventureWorks_Reporting
  reporting.vw_*   views: facts, dimensions, As Of Date
  config.*         physical tables: cutoff, date profiles, coverage, events, rules, metrics
        │  Power Query: parameterized connection, ingestion, data types (full folding)
        ▼
AdventureWorks Sales semantic model (Import, PBIP/TMDL)
        │  live connection
        ▼
One multi-page report: Executive Overview, Product Performance, Channel & Territory,
Customer Analytics, Reseller & Sales Force (complete); Order & Fulfillment (deferred);
hidden About page, opened from a header information button (Step 33)
```

| Principle | Decision |
|---|---|
| Semantic model | One shared enterprise model |
| Report | **One multi-page report** on that model, with a page navigator and synchronized global slicers (approved 2026-12-10; replaces the earlier plan for separate thin reports) |
| Schema | Star schema: four fact tables at different grains (sales order lines, quota quarters, customer and reseller month-end snapshots) and seven dimensions, joined by 14 many-to-one, single-direction relationships (§7.2) |
| Transformations | Reusable logic in SQL; Power Query minimal; DAX only for query-time selection, time intelligence and comparability |
| Business rules | Reporting policy and known source anomalies held as data in SQL configuration tables, evaluated by reusable DAX |
| Transactions | Keep all source transactions on their recorded dates; never redistribute or silently exclude them |
| Validation | Independent reconciliation against the original warehouse tables, gated layer by layer ([validation.md](validation.md)) |

## 4. Naming conventions

Approved; these take precedence over conflicting generic authoring-skill conventions.

| Object | Convention | Examples |
|---|---|---|
| Fact table | `Fact_` + PascalCase | `Fact_Sales` |
| Dimension table | `Dim_` + PascalCase | `Dim_Customer`, `Dim_Date`, `Dim_Product`, `Dim_SalesChannel`, `Dim_SalesTerritory` |
| Measure table | `*Measures` | `*Measures` |
| Disconnected parameter table | `Param_` | `Param_AsOfDate`, `Param_ReportingPeriod`, `Param_CalendarType`, `Param_TrendType`, `Param_MatrixKPI`, `Param_TrendKPI` |
| Configuration and metadata table | `Config_` | `Config_ReportingCutoff`, `Config_MetricCatalog` |
| Calculation group | `Calc_` | `Calc_Comparison` |
| Column | Title case with spaces; `Key` suffix for relationship identifiers | `Fiscal Year`, `Product Key` |
| Measure | Business-friendly; approved glossary names ([metrics.md](metrics.md) §2) | `Net Sales`, `Gross Margin %`, `Active Customers` |
| SQL reporting view | `vw_` prefix, mirroring the model table | `reporting.vw_Fact_Sales` |
| SQL configuration table | PascalCase in schema `config` | `config.ReportingCutoff` |

Technical keys and helper columns are hidden. Measures are organized in display folders (§11).

## 5. SQL reporting layer

### 5.1 Database and schemas

| Item | Decision |
|---|---|
| Database | `AdventureWorks_Reporting` on `localhost` |
| `reporting` schema | Views only: facts, dimensions and the As Of Date list |
| `config` schema | Physical tables: maintained reporting policy and metadata |
| Source access | `SELECT` through three-part names into `AdventureWorksDW2025` only |
| Physical fact or dimension tables | Not used unless performance evidence justifies them |

### 5.2 Script organization

| Folder | Contents |
|---|---|
| `sql/deployment/` | Database and schema creation, ordered deployment runbook, pre-deployment inventory |
| `sql/reporting/` | One script per `vw_` view |
| `sql/config/` | Configuration table definitions and versioned data scripts |
| `sql/validation/` | Automated, read-only validation and benchmark queries ([validation.md](validation.md)) |
| `sql/discovery/` | Read-only source profiling scripts that reproduce discovery findings ([data-discovery.md](data-discovery.md)); never deployed |

### 5.3 Deployment standards

- Every object is reproducible from version-controlled scripts; nothing is created by hand.
- Each script asserts the target database (`DB_NAME()`) before acting and never writes to either source database.
- Database, schemas and tables are created only if absent. Scripts never `DROP` or truncate.
- Table structure changes are explicit, reviewed migration scripts, never silent replacement.
- Views are deployed with `CREATE OR ALTER` only in an authorized deployment, after a pre-deployment inventory reports which objects exist and will change. A view holds no data.
- Configuration data changes are explicit, reviewed scripts that preserve history (for example, a new cutoff row is inserted and the previous one deactivated), not overwrite-by-merge.
- Each deployment is followed by the SQL validation gate (§13).

### 5.4 Objects

| Object | Type | Grain | Purpose |
|---|---|---|---|
| `reporting.vw_Fact_Sales` | View | Sales order line per channel | Union of `FactInternetSales` and `FactResellerSales` with channel, integer keys and source identifiers |
| `reporting.vw_Dim_Customer` | View | Purchasing entity | `DimCustomer` ∪ `DimReseller`, geography flattened in |
| `reporting.vw_Dim_Product` | View | Product version | `DimProduct` with subcategory and category flattened in |
| `reporting.vw_Dim_SalesTerritory` | View | Sales territory region | `DimSalesTerritory` |
| `reporting.vw_Dim_SalesChannel` | View | Sales channel | Two derived rows: Internet, Reseller |
| `reporting.vw_Dim_Date` | View | Day | Dates from `DimDate`; all calendar, fiscal and week attributes derived in SQL |
| `reporting.vw_Param_AsOfDate` | View | Selectable day | Dates up to the active cutoff with report date-profile flags |
| `config.ReportingCutoff` | Table | Cutoff version | Approved cutoff, approval date, rationale, active flag (exactly one active row) |
| `config.DateSelectionProfile` | Table | Report profile | Selection granularity, earliest selectable date, partial months allowed |
| `config.CoverageBoundary` | Table | Channel boundary version (one active per channel) | Accepted historical coverage start and end, basis and validation status |
| `config.SourceDataEvent` | Table | Known event | Verified source anomalies and changes, with qualified attributions |
| `config.ComparisonRule` | Table | Rule | Approved comparability rules, scope, action, message, precedence |
| `config.MetricCatalog` | Table | Metric | Metric code, measure name, format, favorable direction, variance unit, rule sensitivities |
| `reporting.vw_Dim_Order` | View | Channel-qualified sales order | Order sequencing per purchasing entity (§5.5) |
| `reporting.vw_Fact_CustomerSnapshot` | View | Internet consumer × calendar month-end | Point-in-time customer state (§5.5) |
| `config.CustomerThreshold` | Table | Band or threshold | Recency, frequency and inactivity bounds (inclusive; NULL upper bound is open-ended) |
| `vw_Dim_Employee`, `vw_Fact_SalesQuota`, `vw_Fact_ResellerSnapshot`, `config.ResellerAccountThreshold` | Views and table | §5.6 | Reseller & Sales Force foundation |

### 5.5 Customer Analytics foundation (Step 28.1, deployed 2026-12-11)

Business rules: [metrics.md](metrics.md) §9. Page: [specs/customer-analytics.md](specs/customer-analytics.md).

| Object | Logic (SQL window functions) | Leakage guarantee |
|---|---|---|
| `vw_Dim_Order` (31,455 rows) | Order headers from both facts, grouped by order number, entity and date (a violation duplicates the key and fails the grain test and model relationship). Per type-qualified `Customer Key`: `ROW_NUMBER` (Order Sequence), `LAG` (Prior Order Date), `FIRST_VALUE … ROWS UNBOUNDED PRECEDING` (First Observed Order Date), ordered by order date then `SalesOrderNumber` (deterministic for same-day orders). Order Type uses the active Inactivity threshold. `Order Key` uses the `vw_Fact_Sales` encoding | Every column depends only on the entity's orders on or before the row's date, so later orders never change a row. Independent of the reporting cutoff; all transactions retained |
| `vw_Fact_CustomerSnapshot` (184,651 rows) | Customer × month-end spine from each customer's first order month to the active cutoff; running `SUM`/`MIN`/`MAX … ROWS UNBOUNDED PRECEDING` for orders, Net Sales, Gross Profit, first and last order; territory carried forward with a running `COUNT` group plus `MAX` per group; `NTILE(10)` value decile per snapshot date over the whole observed Internet population, ordered by Net Sales To Date descending then Customer Key | To-date values use only orders on or before the snapshot date; orders after the cutoff are excluded; customers appear only from their first observed month-end |

- **Date coverage:** 35 month-ends, 2011-01-31 (end of the month of the active Internet coverage start) to 2013-11-30 (the active cutoff). Both bounds come from `config`, not literals. No active cutoff or coverage row: no rows. Orders on 2010-12-29 to 2010-12-31 count towards the to-date values.
- **Fail loudly:** a band value matching zero or more than one active `config.CustomerThreshold` row, or a missing Inactivity row, raises a conversion error instead of returning a wrong band.
- **Bands and thresholds** are configuration (`sql/config/80_create_customer_threshold.sql`); the five flow metrics are registered in `config.MetricCatalog` (`81_add_customer_metrics.sql`). Point-in-time snapshot measures have no CY/PY and are not registered.
- **Power Query:** ingestion and data types only, as elsewhere.

**Model relationships (built in Step 28.2, 2026-12-11; all active, many-to-one):**

| From (many) | To (one) | Direction | Note |
|---|---|---|---|
| `Fact_Sales[Order Key]` | `Dim_Order[Order Key]` | Single, dimension filters fact | Order attributes filter order lines; every existing slicer, measure and total stays valid |
| `Fact_CustomerSnapshot[Customer Key]` | `Dim_Customer[Customer Key]` | Single | Customer and country filters |
| `Fact_CustomerSnapshot[Sales Territory Key]` | `Dim_SalesTerritory[Sales Territory Key]` | Single | Territory filter selects members; it never changes the stored decile |

- **Ambiguity review:** `Dim_Order[Customer Key]`, `[Sales Channel Key]` and its dates are attributes, **not** relationship keys, and the model does not load them (Step 28.2 loads Order Key, Order Sequence, Is First Observed Order, First Observed Order Date, First Observed Year, Order Type and its sort). Relating them would create a second path from `Dim_Customer`, `Dim_SalesChannel` or `Dim_Date` to `Fact_Sales`. The two facts share `Dim_Customer` and `Dim_SalesTerritory` through single-direction relationships, with no fact-to-fact or bidirectional relationship, so every filter path is unique.
- `Fact_CustomerSnapshot` has **no** relationship to `Dim_Date` or `Param_AsOfDate`. Measures select `[Snapshot Date] = [Effective As Of Date]`, so a calendar axis can't sum snapshots across dates, and the Month Ending slicer drives it as on the other pages.
- `Dim_Customer` has no channel or product relationship to the snapshot. On the Customer Analytics page, Sales Channel is fixed to Internet and Product Category is removed (spec §2).

### 5.6 Reseller & Sales Force foundation (Step 29.2, deployed 2026-12-12; page complete 2026-12-13)

Business rules: [metrics.md](metrics.md) §10. Page and model design: [specs/reseller-sales-force.md](specs/reseller-sales-force.md).

| Object | Grain | Logic |
|---|---|---|
| `vw_Dim_Employee` (18 rows) | Selling employee, plus key -1 for Internet lines | Role and Sales Group from the manager hierarchy; source sales territory deliberately excluded |
| `vw_Fact_SalesQuota` (163 rows) | Employee × quota quarter | Nearest quarter start; more than 7 days or a duplicate raises a conversion error; source date and labels kept |
| `vw_Fact_Sales` (column added) | Order line | `Employee Key`: credited salesperson; -1 on Internet lines |
| `vw_Dim_Order` (columns added) | Order | Reseller only: `Months Since Prior Order`, `Is Reactivation Order`. Existing columns unchanged |
| `vw_Fact_ResellerSnapshot` (14,083 rows) | Reseller × month-end, 2011-01-31 to the cutoff | Running to-date and trailing 12/24-month windows; status, trend and value tier; observed owner from the latest order (ties: highest order number) |
| `config.ResellerAccountThreshold` | Band or threshold | Status, reactivation, trend tolerance and tier bounds; separate from the day-based consumer thresholds |

Leakage guarantee: snapshot rows use only orders on or before the snapshot date. Value tiers are stored per snapshot, so report filters cannot redefine them. Scripts: `sql/config/83`–`85`; checks: `sql/validation/110` and `111`.

## 6. Identifier strategy

Phase 1 uses **deterministic integer keys** computed in the views. Persisted surrogate-key mapping and its ETL are **[Deferred]** to Phase 2. All model identifier keys are Whole Number (Int64).

| Key | Phase 1 encoding | Grain | Status |
|---|---|---|---|
| Product Key | Source `ProductKey` preserved (product-version key) | Product version | Approved |
| Sales Territory Key | Source `SalesTerritoryKey` preserved | Region | Approved |
| Date | Source `FullDateAlternateKey` as a date; integer `Date Key` (yyyymmdd) retained hidden | Day | Approved |
| Sales Channel Key | 1 = Internet, 2 = Reseller | Channel | Approved |
| Customer Key | Consumer: `CAST(CustomerKey AS BIGINT) * 2`; Reseller: `CAST(ResellerKey AS BIGINT) * 2 + 1` | Purchasing entity (type-qualified) | Approved; source-side validation passed 2026-12-09 [V]; view-level KEY-03 passed at G1 ([validation.md](validation.md) §9.1) |
| Order Key | `CAST(SUBSTRING(SalesOrderNumber, 3, 5) AS INT) * 2` (Internet, even); `* 2 + 1` (Reseller, odd). `CAST`, not `TRY_CAST` | Order; **repeats across its order lines**, not unique per fact row | Approved; source-side validation passed 2026-12-09 [V] (all 121,253 numbers are `SO` + 5 digits; 31,455 orders map one-to-one to 31,455 keys; maximum key 150,247); view-level KEY-02 passed at G1 ([validation.md](validation.md) §9.1) |

- **[V]** Consumer and reseller surrogate keys are each one-to-one with their business keys, and no consumer or reseller has versions (discovery §11.4). The source surrogate keys are therefore valid purchasing-entity identifiers for the approved Active Customers definition.
- **[V]** No order number is shared between channels, but nothing enforces separation (discovery §11.4); hence channel qualification.
- **Order numbers are not assumed convertible.** KEY-01 confirmed the prefix, five-digit remainder, length and absence of nulls in both facts (2026-12-09). `CAST` is used so any future malformed order number fails the refresh loudly instead of becoming NULL; KEY-01 stays in the validation set and must be re-run when source data changes.
- **[V] Customer identity (2026-12-09):** `CustomerAlternateKey` (18,484) and `ResellerAlternateKey` (701) have no NULLs or duplicates, and no business key has more than one surrogate key. The 19,185 generated Customer Keys are collision-free with correct parity, and 19,119 entities (18,484 consumers + 635 resellers) have recorded sales, so type-qualified keys preserve the Active Customers definition. No identity conflict was found.
- Source identifiers are retained in `vw_Fact_Sales` for validation and reconciliation: channel, `SalesOrderNumber`, `SalesOrderLineNumber`, source customer or reseller key. They are not loaded into the model unless a requirement needs them.

Key validation (details in [validation.md](validation.md)): stability across refreshes, uniqueness at the intended grain, no nulls, integer range and overflow, no collisions between channels or entity types, referential integrity, and business-entity identity (one key per source entity and vice versa).

## 7. Semantic model

### 7.1 Tables

| Table | Grain | Key | Key columns and attributes | Source |
|---|---|---|---|---|
| `Fact_Sales` | Sales order line per channel | None loaded (grain key stays in SQL) | Sales Channel Key, Order Date, Product Key, Sales Territory Key, Customer Key, Order Key (all hidden); Order Quantity, Sales Amount, Total Product Cost (hidden, behind explicit measures) | `vw_Fact_Sales` |
| `Dim_Customer` | Purchasing entity | Customer Key | Customer Type (Consumer, Reseller), customer or reseller name as approved, country, state or province, city; type-specific attributes show "Not applicable" for the other type; personal fields excluded | `vw_Dim_Customer` |
| `Dim_Date` | Day | Date | Calendar, fiscal and week attributes (§8.2); marked as the date table | `vw_Dim_Date` |
| `Dim_Product` | Product version | Product Key | Product, Product Code, model, subcategory, category, color, size, line, class, style; version dates and standard cost excluded | `vw_Dim_Product` |
| `Dim_SalesChannel` | Channel | Sales Channel Key | Sales Channel (sorted by Sales Channel Key) | `vw_Dim_SalesChannel` |
| `Dim_SalesTerritory` | Region | Sales Territory Key | Region, country, group, sort | `vw_Dim_SalesTerritory` |
| `*Measures` | — | — | All explicit measures | Model |
| `Param_AsOfDate` | Selectable day | — | As Of Date, Is Month End, Is Reporting Cutoff, one selectable flag per approved report date profile (now: Executive Overview Selectable) | `vw_Param_AsOfDate` |
| `Param_ReportingPeriod` | Period | — | Daily, WTD, MTD, QTD, YTD, R12M with sort | Model (static) |
| `Param_CalendarType` | Calendar | — | Fiscal, Calendar | Model (static) |
| `Param_TrendType` | Trend type | — | Monthly CY vs PY, Trailing 12 Months, Cumulative YTD | Model (static) |
| `Param_TrendContext` | — | — | Hidden internal switch for trend warnings (§7.6) | Model (static) |
| `Param_MatrixKPI`, `Param_TrendKPI` | KPI option | — | Two independent field parameters over the six primary KPIs: performance matrix and historical trend (§7.7) | Model (field parameter) |
| `Param_ProductTrendKPI`, `Param_ChannelTrendKPI` | KPI option | — | Field parameters for the Product Performance and Channel & Territory trends | Model (field parameter) |
| `Calc_Comparison` | — | — | Calculation group (§9.2) | Model |
| `Config_ReportingCutoff`, `Config_CoverageBoundary`, `Config_SourceDataEvent`, `Config_ComparisonRule`, `Config_MetricCatalog`, `Config_ComparisonRuleMetric`, `Config_ComparisonRuleCondition` | As SQL | — | Hidden; read by DAX | `config.*` |
| `Dim_Order` | Channel-qualified sales order | Order Key | Order Key, Order Sequence, Is First Observed Order, First Observed Order Date (hidden); First Observed Year, Order Type (sorted by hidden Order Type Sort) | `vw_Dim_Order` (Step 28.2) |
| `Fact_CustomerSnapshot` | Internet consumer × calendar month-end | None loaded | Snapshot Date, Customer Key, Sales Territory Key and the to-date values (hidden, behind measures); First Observed Year, Recency Band, Frequency Band (sorted by hidden sort columns), Net Sales Value Decile | `vw_Fact_CustomerSnapshot` (Step 28.2) |
| `Param_CustomerLifecycleMetric`, `Param_CustomerValueMetric` | Metric option | — | Field parameters for the Customer Analytics lifecycle matrix and value concentration visual | Model (field parameter) |
| `Dim_Employee` | Selling employee (+ -1 Internet) | Employee Key | Employee Name, Job Title, Employee Role, Manager Name, Sales Group; keys hidden | `vw_Dim_Employee` (Step 29.3) |
| `Fact_SalesQuota` | Employee × quota quarter | None loaded | Employee Key, Quota Quarter Start / End, Sales Amount Quota, Source Quota Date, Date Offset Days (all hidden, behind the Quota measures) | `vw_Fact_SalesQuota` (Step 29.3) |
| `Fact_ResellerSnapshot` | Reseller × calendar month-end | None loaded | Keys and T12M values hidden; Last Order Date, Months Since Last Order, Account Status, Account Trend, Value Tier (sorted by hidden sort columns) | `vw_Fact_ResellerSnapshot` (Step 29.3) |
| `Param_AccountBridge` | Bridge step | — | Bridge Step (sorted by hidden Bridge Step Sort), hidden Class Code; seven static rows | Model (static, Step 29.3) |

- **Product:** join on Product Key only; never look up versions by date (discovery §7 issue 1).
- **Independent dimensions retained (approved 2026-12-09 consolidation review):** `Dim_SalesChannel` and `Dim_SalesTerritory` stay separate from `Dim_Customer`, with their foreign keys in `Fact_Sales`; flattening was evaluated and rejected. Customer Type (who the buyer is) and Sales Channel (how the order was placed) correspond one-to-one in the current source, because each fact table carries one purchasing-entity type, but they are different business concepts and both are kept. The sales territory recorded on each transaction is preserved; it matches the customer's geography territory on every line today [V] (discovery §5), which is not guaranteed in future sources.
- **Geographic naming:** `Dim_Customer` exposes **Customer Country** (where the buyer is located) and `Dim_SalesTerritory` exposes **Sales Territory Country** (the sales region's country). Both are preserved.
- **Territory:** analyze by the fact's territory (discovery §5). Geography is flattened into `Dim_Customer`, so there is no second path to territory.
- `Sales Territory` key 11 (`NA`) has no sales in either fact [V] and is **excluded** in `vw_Dim_SalesTerritory` (approved 2026-12-09, leaving 10 members). KEY-04c re-verifies the exclusion on every deployment; if a fact row ever references key 11 it fails and the exclusion is reconsidered.
- **[Deferred]:** Due and Ship dates (as inactive relationships to `Dim_Date`; profiled 2026-12-13 as fixed offsets of the order date, so they would add no analytical information, discovery §14), Promotion, Currency, discount, tax and freight columns, order and line numbers in the model. Employee was added in Step 29.3 (`Dim_Employee`, `Fact_Sales[Employee Key]`).

### 7.2 Relationships

The model has **14 relationships**. All are many-to-one from a fact table to a dimension, single-direction (the dimension filters the fact) and active. There are no bidirectional, many-to-many or fact-to-fact relationships. Source: `definition/relationships.tmdl`.

![Model View of the AdventureWorks Sales semantic model](../assets/screenshots/enterprise-model.png)

| # | From (many) | Column | To (one) | Column | Meaning |
|---:|---|---|---|---|---|
| 1 | `Fact_Sales` | Order Date | `Dim_Date` | Date | Order date is the reporting date |
| 2 | `Fact_Sales` | Product Key | `Dim_Product` | Product Key | Product version |
| 3 | `Fact_Sales` | Customer Key | `Dim_Customer` | Customer Key | Consumer or reseller |
| 4 | `Fact_Sales` | Sales Channel Key | `Dim_SalesChannel` | Sales Channel Key | Internet or Reseller |
| 5 | `Fact_Sales` | Sales Territory Key | `Dim_SalesTerritory` | Sales Territory Key | Territory recorded on the line |
| 6 | `Fact_Sales` | Order Key | `Dim_Order` | Order Key | Order sequence and type |
| 7 | `Fact_Sales` | Employee Key | `Dim_Employee` | Employee Key | Credited representative |
| 8 | `Fact_SalesQuota` | Employee Key | `Dim_Employee` | Employee Key | Quota holder |
| 9 | `Fact_SalesQuota` | Quota Quarter Start | `Dim_Date` | Date | Quota quarter |
| 10 | `Fact_CustomerSnapshot` | Customer Key | `Dim_Customer` | Customer Key | Consumer |
| 11 | `Fact_CustomerSnapshot` | Sales Territory Key | `Dim_SalesTerritory` | Sales Territory Key | Territory carried forward |
| 12 | `Fact_ResellerSnapshot` | Customer Key | `Dim_Customer` | Customer Key | Reseller |
| 13 | `Fact_ResellerSnapshot` | Sales Territory Key | `Dim_SalesTerritory` | Sales Territory Key | Territory |
| 14 | `Fact_ResellerSnapshot` | Observed Owner Employee Key | `Dim_Employee` | Employee Key | Inferred account owner |

**Design notes**
- Every filter path runs from a dimension into a fact, so there is no ambiguous path and no fact filters another fact.
- Neither snapshot fact is related to `Dim_Date`: snapshot measures select one snapshot date explicitly, such as `[Customer Snapshot Date]`, so values are never summed across months (§5.5, §5.6).
- Quota-quarter eligibility is decided by the measures, not by the `Dim_Date` relationship alone. Measures: [metrics.md](metrics.md) §10.1.
- `config.ResellerAccountThreshold` is not loaded: its bands are applied in SQL and reach the model as columns.
- The relationships were added in three stages: five with the core model, three for Customer Analytics (Step 28.2) and six for Reseller & Sales Force (Step 29.3).

**Disconnected tables (21):** `*Measures`; the calculation group `Calc_Comparison`; the hidden metadata tables `Config_ReportingCutoff`, `Config_CoverageBoundary`, `Config_SourceDataEvent`, `Config_ComparisonRule`, `Config_ComparisonRuleMetric`, `Config_ComparisonRuleCondition` and `Config_MetricCatalog`; and the parameter tables `Param_AsOfDate`, `Param_ReportingPeriod`, `Param_CalendarType`, `Param_TrendType`, `Param_TrendContext`, `Param_AccountBridge`, `Param_MatrixKPI`, `Param_TrendKPI`, `Param_ProductTrendKPI`, `Param_ChannelTrendKPI`, `Param_CustomerLifecycleMetric` and `Param_CustomerValueMetric`.

### 7.3 Storage, refresh and performance

| Topic | Decision |
|---|---|
| Storage mode | Import |
| Refresh | Manual or on demand. A refresh is required after any approved configuration change |
| Power Query | Parameters for server and database; navigation to `vw_` views and `Config_` tables; data types; minimal necessary transformations; full query folding expected |
| Model settings | Auto date/time disabled; implicit measures discouraged; unnecessary columns excluded; technical columns hidden; `isAvailableInMdx = false` on hidden, unreferenced columns only: never on a sort-by target or source, a field parameter group-by column or a hierarchy level (the engine needs their attribute hierarchies; checked by `dax/validation/check_model_metadata.ps1`) |
| Data types | Int64 keys; Date for dates; Fixed Decimal for amounts; Int64 for quantities |
| **[Deferred]** | Aggregation tables, incremental refresh, DirectQuery, composite models |
| Baselines first | SQL, refresh, VertiPaq and DAX performance baselines are recorded before any further optimization ([validation.md](validation.md) §7) |

### 7.4 Implemented core model (Milestone 2, 2026-12-09)

Built with `powerbi-modeling-mcp` against Power BI Desktop 2.160.1233.0 and serialized to TMDL by the same tool; no TMDL was hand-written. Saved in `powerbi/AdventureWorks Sales.SemanticModel/` (compatibility level 1606, the Desktop default, not forced). Validation: [validation.md](validation.md) §9.2.

| Item | Implemented |
|---|---|
| Model | Name `AdventureWorks Sales`; Import; auto date/time off; implicit measures discouraged; `Server` and `Database` text parameters (`localhost`, `AdventureWorks_Reporting`) |
| Queries | Per table: `Sql.Database(Server, Database)`, navigation to the `reporting.vw_*` view, explicit column selection where audit columns are excluded, and type steps. Each folds to one `SELECT` of the listed columns (G2) |
| Columns | 58 source-backed columns: Fact_Sales 9, Dim_Date 25, Dim_Product 11, Dim_Customer 7, Dim_SalesChannel 2, Dim_SalesTerritory 4. All `Source …` audit columns excluded. Dim_Date keeps `Week End Date` for future weekly reporting |
| Hidden columns | All Fact_Sales columns, every `… Key`, `Date Key`, and sort-helper numbers (`Month Number`, `Month Year Sort`, `Calendar Quarter Number`, `Fiscal Year/Quarter/Period Number`, `Weekday Number`) |
| Sorting | Month Name, Month Year, Calendar Quarter, Fiscal Year, Fiscal Quarter, Fiscal Period, Weekday by their number columns; Sales Channel by Sales Channel Key. Product category and territory attributes sort alphabetically (the views have no sort columns; approved) |
| Hierarchies | Dim_Date: Calendar Hierarchy, Fiscal Hierarchy; Dim_Product: Product Hierarchy; Dim_Customer: Customer Geography Hierarchy; Dim_SalesTerritory: Sales Territory Hierarchy |
| Date table | `Dim_Date` marked on `Date` (data category Time); `Fact_Sales[Order Date]` is the active relationship |
| Measures (9, in `*Measures`) | Net Sales, Standard Product Cost, Gross Profit, Gross Margin %, Orders, Units Sold, Active Customers, Active Consumers, Active Resellers; display folders Sales, Profitability, Volume, Customers; each has a description citing [metrics.md](metrics.md) §2 |
| Active Consumers / Resellers | `CALCULATE([Active Customers], KEEPFILTERS('Dim_Customer'[Customer Type] = "Consumer"))`, and the same with `"Reseller"`. Customer Type describes the purchasing entity; Sales Channel describes the transaction. They correspond one-to-one in the current data but are kept distinct |
| Not yet built (at Milestone 2) | `Param_` and `Config_` tables, time intelligence, `Calc_Comparison`: built in Milestone 3 (§7.5). Comparability logic: Milestone 4 (§10). Trend items and `Param_TrendType`: Milestone 5 batch G5A (§7.6). KPI selectors: batch G5B (§7.7). Formats and titles: batch G5C (§7.8) |
| Tooling-imposed objects | One hidden system `RowNumber` column per table, and a hidden `Placeholder` column in `*Measures` (a table needs a column). Neither counts toward the 58 |
| Report shell | `powerbi/Executive Overview.pbip` and `Executive Overview.Report/` were scaffolded with `powerbi-report-author scaffold` (one empty page, base theme, `byPath` binding to the model). No design, visuals or theme work |

### 7.5 Implemented reporting date and time intelligence (Milestone 3, 2026-12-09)

Built with `powerbi-modeling-mcp` against the open `Executive Overview` project and serialized to TMDL by the same tool; compatibility level stays 1606; no relationships, star-schema objects or base measures changed. Validation: [validation.md](validation.md) §9.3. DAX lives in the model (TMDL); this section records the design, not the code.

**Tables (all disconnected; 5 relationships, unchanged)**

| Table | Source | Columns (hidden in italics) |
|---|---|---|
| `Param_AsOfDate` | `reporting.vw_Param_AsOfDate` (3,256 days, 2005-01-01 to the cutoff) | As Of Date; *Is Month End*, *Is Reporting Cutoff*, *Executive Overview Selectable* (12 month-ends, 2012-12-31 to 2013-11-30) |
| `Param_ReportingPeriod` | DAX `DATATABLE` (static) | Reporting Period (Daily, WTD, MTD, QTD, YTD, R12M; sorted by) *Reporting Period Sort* 1–6; *Is Default* (YTD) |
| `Param_CalendarType` | DAX `DATATABLE` (static) | Calendar Type (Fiscal, Calendar; sorted by) *Calendar Type Sort*; *Is Default* (Fiscal) |
| `Config_ReportingCutoff` (hidden) | `config.ReportingCutoff`, all rows | *Cutoff Date*, *Approval Status*, *Approved Date*, *Is Active* |
| `Config_MetricCatalog` (hidden) | `config.MetricCatalog`, all rows | *Metric Code*, *Measure Name*, *Metric Role*, *Variance Unit*, *Supports Relative Variance*, *Sort Order*, *Approval Status*. Sensitivity flags, favorable direction and format strings are loaded with the milestone that uses them |
| `Calc_Comparison` | Calculation group | Comparison: CY, PY, Var, Var % (ordinals 0–3) |

Milestone 4 added `Config_ComparisonRule`, `Config_SourceDataEvent` and `Config_CoverageBoundary` (§10) and loaded favorable direction and the sensitivity flags into `Config_MetricCatalog`. `Param_TrendType` was added in Milestone 5 (§7.6); the KPI selectors in batch G5B (§7.7). Future daily-selection reports reuse `Param_AsOfDate` with a new profile flag added to `vw_Param_AsOfDate`.

**Measures added to `*Measures` (8)**

| Folder | Measure | Rule |
|---|---|---|
| Reporting Date | Approved Reporting Cutoff | The active approved row of `Config_ReportingCutoff`; blank unless exactly one is active. The only source of the cutoff date |
| Reporting Date | Effective As Of Date | As Of Date not filtered → cutoff (default and reset). Exactly one As Of Date in context → that date, capped at the cutoff. Several, or none (filter matching no selectable date) → blank, which blanks every window and comparison |
| Reporting Date | Selected Reporting Period, Selected Calendar Type | Table not filtered → the `Is Default` row; one value → that value; otherwise blank |
| Internal (hidden) | CY Window Start, CY Window End, PY Window Start, PY Window End | The centralized window definitions below; blank when any parameter is invalid |

**Effective date rules.** The report profile filter must be applied to the profile flag column (for example `Executive Overview Selectable = True`), never to `As Of Date`, so that "no selection" still resolves to the cutoff; a selected date the profile excludes yields blank. Model-side reset = clearing the As Of Date selection (validated); the reset bookmark itself is built with the report.

**Reporting windows** (from Effective As Of Date E, period, calendar type; metrics.md §5)

| Period | CY start | CY end | PY start | PY end |
|---|---|---|---|---|
| Daily | E | E | CY start − 364 | E − 364 |
| WTD | `Dim_Date[Week Start Date]` of E (Monday) | E | CY start − 364 | E − 364 |
| MTD | 1st of E's month | E | `EDATE`(CY start, −12) | month-end E → `EOMONTH`(E, −12) (2013-02-28 → 2012-02-29); otherwise `EDATE`(E, −12) |
| QTD | 1st of E's calendar quarter (fiscal quarters share boundaries) | E | as MTD | as MTD |
| YTD | Fiscal: `Dim_Date[Fiscal Year Start]` of E; Calendar: 1 January | E | as MTD | as MTD |
| R12M | month-end E: day after `EOMONTH`(E, −12); otherwise blank (partial-month R12M **[Deferred]**) | E | as MTD | as MTD |

Week and fiscal-year boundaries come from the SQL-derived `Dim_Date` attributes; the rest is date arithmetic. Windows depend only on the parameters, never on the Dim_Date filter context, so evaluating them inside an already-shifted context returns the same window.

**`Calc_Comparison` items**

| Item | Definition | Format string |
|---|---|---|
| CY | `CALCULATE(SELECTEDMEASURE(), REMOVEFILTERS(Dim_Date), DATESBETWEEN(Dim_Date[Date], CY start, CY end))`; blank when the window is blank | Base measure's |
| PY | Same over the PY window | Base measure's |
| Var | CY − PY, each obtained by switching the item (`CALCULATE(SELECTEDMEASURE(), Comparison = "CY")`); blank if either is blank. For Gross Margin % (Variance Unit = PercentagePoints) this is the percentage-point difference | Dynamic, signed (§7.8) |
| Var % | (CY − PY) ÷ PY when both are non-blank and PY > 0; blank otherwise; blank when Supports Relative Variance = False (Gross Margin %) | `+0.0%;-0.0%;0.0%` for approved metrics (§7.8) |
| Multiple or empty item selection | Approved metrics blank (never an all-history total); other measures pass through | Base measure's |

- **Eligibility:** each item transforms a measure only if `SELECTEDMEASURENAME()` is in `Config_MetricCatalog[Measure Name]` with Approval Status = Approved (the nine base measures). Everything else (reporting-date helpers, window measures, future titles, metadata, warnings) returns `SELECTEDMEASURE()` unchanged.
- **Filter context:** CY and PY replace any `Dim_Date` filter with the window and keep every other filter (channel, territory, product, customer). Distinct counts and ratios are evaluated once over the whole window. Visuals must therefore not slice the comparison by `Dim_Date` attributes; trend items (Milestone 5) handle month context.
- **Observed engine behavior (validated):** a calculation item is applied to the measure referenced in its context, not to measures nested inside a pass-through measure. A measure that wraps an approved metric is therefore not transformed. Display and trend logic that must transform a KPI belongs in calculation items, not in wrapper measures.
- **Matrix totals:** with periods on rows, a grand-total row has no period filter and shows the default (YTD) window; with items on columns, a total column has no item filter and shows the base all-history value. Report visuals turn these totals off (Milestone 5–6).
- **No precedence** is set; it must be when a second calculation group is added.

**Comparability (added in Milestone 4).** At G3 these items delivered mathematical comparisons only. Milestone 4 added warnings beside them (§10) without changing CY, PY, Var or Var %.

**DAX user-defined functions (evaluated, not adopted).** The engine in Power BI Desktop 2.160.1233.0 executes query-scoped `DEFINE FUNCTION`, but model-persisted functions require compatibility level 1702 or higher (TOM requirement; not tested with a model write, to avoid any level change), and the model is at 1606 (no functions exist). Raising the level is out of scope without separate approval, and the benefit is small: the window logic is four short helper measures and the eligibility test is one repeated, catalog-driven expression. Decision: hidden helper measures. Revisit only with an approved compatibility-level change.

**Performance baseline** (cold cache, same machine; recorded, not optimized): six-period matrix for one KPI × four items 337 ms; six KPI cards × four items 1,868 ms (96 % formula engine, peak about 218 MB). Window measures are re-evaluated for every cell and nested measure; optimization candidates are recorded for PERF-05 (G5).

### 7.6 Implemented historical trends (Milestone 5, batch G5A, 2026-12-09)

Built with `powerbi-modeling-mcp` and serialized to TMDL by the same tool; compatibility level 1606; relationships (5), base measures and the existing calculation items are unchanged. Validation: [validation.md](validation.md) §9.6.

**Design:** a trend point is an existing comparison re-anchored to one month. Each trend item re-evaluates an existing item (CY, PY, Var, Var %, Comparison Message) with the As Of Date set to the point and the period set to MTD (monthly values) or YTD (cumulative), so window alignment, variance safeguards, distinct-count and ratio recalculation and warning rules have a single implementation.

**Axis:** any `Dim_Date` month column (for example `Month Year`). Items return a value only when exactly one month is in context and it belongs to the trend range: the 12 months of the fiscal or calendar year containing the effective date (Monthly CY vs PY, Cumulative YTD), or the 12 months ending with its month (Trailing 12 Months). Totals and other months are blank.

| Added object | Content |
|---|---|
| `Param_TrendType` | Static: Monthly CY vs PY (default), Trailing 12 Months, Cumulative YTD |
| `Param_TrendContext` (hidden) | One-row internal switch. When filtered, `PY Window Start` and `PY Window End` equal the CY window, so a prior-year-only point is tested for warnings on the displayed window alone |
| Measure `Selected Trend Type` (Reporting Date) | As the other `Selected …` measures |
| Measures `Trend Axis Month End`, `Trend CY As Of`, `Trend Window Period` (hidden) | Month on the axis if in range; the point's As Of Date (blank after the effective date); MTD or YTD |
| Changed: `PY Window Start`, `PY Window End` | Only the `Param_TrendContext` branch added |

| `Calc_Comparison` item (ordinal) | Returns |
|---|---|
| Trend CY (9) | Month value, or year to the month. Blank after the effective date |
| Trend PY (10) | Displayed prior year: full context for Monthly and Cumulative YTD (all 12 months); for Trailing 12 Months, the comparable prior year |
| Trend PY Comparable (11) | The variance base (equivalent elapsed dates). Equals Trend PY for completed months |
| Trend Var (12), Trend Var % (13) | Variance against the comparable prior year |
| Trend Comparison Message (14) | Warnings for the point; on prior-year-only points, for the displayed prior-year window |

All trend items ignore the Reporting Period selection and any report profile filter on the As Of Date (trend months before the earliest selectable date have values), and keep business dimension filters. KPI selection uses any of the approved measures (selector: §7.7). Trend display, direction and status items were added in G5C (§7.8).

### 7.7 Implemented KPI selectors (Milestone 5, batch G5B, 2026-12-09)

Two **native field parameters**, created with `powerbi-modeling-mcp` (`CreateFieldParameter`). No measure, calculation item or relationship was added or changed. Validation: [validation.md](validation.md) §9.7.

| Table | Visible column (slicer) | Used by |
|---|---|---|
| `Param_MatrixKPI` | `Matrix KPI` | Performance matrix |
| `Param_TrendKPI` | `Trend KPI` | Historical trend |

- Options, in order: Net Sales, Gross Profit, Gross Margin %, Orders, Units Sold, Active Customers. Each is a `NAMEOF` reference to the existing measure; hidden `… Fields` and `… Order` columns, `ParameterMetadata` kind 2, and group-by of the label on the fields column.
- Because a visual queries the referenced measure itself, `Calc_Comparison` (comparison and trend items), its format strings and the warnings apply unchanged. A `SWITCH` measure would not have been transformed by the calculation items (§7.5) and would have duplicated measures.
- The tables are disconnected and independent; the KPI cards bind their measures directly and are unaffected.

**Report-side rules (apply when the report is built):**
- A field parameter has **no model-side default**: with nothing selected a visual shows all six measures. Each slicer must be single-select (selection required) and saved with Net Sales selected; Reset Filters restores it.
- Put the field parameter in the visual's values, and the slicer for it on the visible column.
- Titles that name the selected KPI come from `Matrix Title` and `Trend Title` (§7.8). They read the label together with the fields column, because the two form a composite key and plain `SELECTEDVALUE` on the label is not enough.
- If a rename of the option columns is ever needed, recheck the group-by property: renaming through the modeling tool dropped it and it had to be restored.

### 7.8 Implemented formatting and presentation (Milestone 5, batch G5C, 2026-12-09)

Built with `powerbi-modeling-mcp` and serialized to TMDL by the same tool. Compatibility level 1606; no relationship, database or configuration-data change. Numeric results are unchanged. Validation: [validation.md](validation.md) §9.8.

**Single source of format metadata:** `config.MetricCatalog.FormatString`, now loaded as the hidden column `Config_MetricCatalog[Format String]`. Its deployed values (`#,0` for amounts and counts, `0.0%` for Gross Margin %) already matched the approved standard, so no script changed. Base measure format strings are static copies of it (a measure's format cannot reference a table without a dynamic expression); test FMT-M1 keeps the two equal.

| Result | Format | How |
|---|---|---|
| Base measures; CY, PY, Trend CY, Trend PY, Trend PY Comparable | Catalog format | Base measure format string |
| Var, Trend Var | `+f;-f;f`, where `f` is the catalog format | Dynamic format string |
| Var, Trend Var for Gross Margin % (Variance Unit = PercentagePoints) | `+3.1 pp` | Dynamic format string that returns the finished text as a literal, because a numeric format cannot multiply by 100 without printing `%`. The value stays numeric (for example 0.0311) |
| Var %, Trend Var % | `+0.0%;-0.0%;0.0%` | Dynamic format string |
| Var Display, Var % Display | Same text, or **N/A** / **N/M** | Calculation items |

A value that rounds to zero at the displayed precision shows without a sign. Variance Direction is based on the unrounded value, so such a cell can carry −1 or +1. No format contains a currency symbol.

| `Calc_Comparison` item (ordinal) | Returns |
|---|---|
| Trend Var Display (15), Trend Var % Display (16) | The display items re-anchored to the trend point, including N/A and N/M |
| Trend Variance Direction (17), Trend Comparison Status (18) | As the matrix items, per trend point |

All four are blank after the effective date. Display text and warning messages stay separate items: no display item contains a warning.

| Title measure (display folder Display) | Example at the defaults |
|---|---|
| `Matrix Title` | Net Sales by Reporting Period vs Prior Year |
| `Trend Title` | Net Sales: Monthly, FY2014 vs FY2013 |
| `Reporting Context Title` | As of November 30, 2013 \| Fiscal calendar |
| `Period Comparison Title` | Fiscal Year to Date: Jul 1, 2013 to Nov 30, 2013 vs Jul 1, 2012 to Nov 30, 2012 |

With no single KPI selected, the KPI titles read "Selected KPIs". Invalid date or calendar selections produce an instruction or the KPI name only.

## 8. Date and reporting configuration

### 8.1 Distinct date concepts

These are kept separate; none is derived from another.

| Concept | Value | Held in |
|---|---|---|
| Date dimension coverage | Full source range, 2005-01-01 to 2014-12-31 [V], subject to continuity and uniqueness validation | `Dim_Date` |
| Recorded transaction coverage | Internet orders 2010-12-29 to 2014-01-28; reseller 2010-12-29 to 2013-11-29 [V] | Source data |
| Accepted historical coverage | Per channel, for comparability (approved 2026-12-09): Internet 2011-01-01 to 2013-12-31; Reseller 2011-01-01 to 2013-11-30. Not verified completeness | `config.CoverageBoundary` |
| Approved reporting cutoff | 2013-11-30 | `config.ReportingCutoff` |
| Selectable date range | Per report date profile, never later than the cutoff | `config.DateSelectionProfile` → `Param_AsOfDate` |
| Source completeness | Cannot be verified [V] (discovery §11.5); never inferred | — |

### 8.2 Dim_Date attributes

Derived in `vw_Dim_Date`, never from source `FiscalYear` (defective, discovery §4): Date, Date Key, Calendar Year, Calendar Quarter, Month, Month Name, Month Year, Day of Month, Month End Date, Is Month End, Fiscal Year (`FY2014` label and number), Fiscal Quarter, Fiscal Period (P01–P12), Fiscal Year Start, Weekday (Monday = 1), Week Start Date (Monday), and hidden sort and sequence columns. Calendar rules are in [metrics.md](metrics.md) §3.

### 8.3 Reporting date selection

| Requirement | Design |
|---|---|
| Central cutoff | One active row in `config.ReportingCutoff`; measures never contain the date |
| Date profiles | `config.DateSelectionProfile`. Every current page uses the Executive Overview profile (month-end only, earliest 2012-12-31). The seeded Reseller Sales and Internet Sales profiles, both `Deferred`, were for standalone pages that were later eliminated (§12) and are not used |
| Selectable list | `Param_AsOfDate` holds dates up to the active cutoff, with one flag per profile |
| Report restriction | A locked, hidden report-level filter on the profile flag. One profile is in use; a page that needed another would move the filter to page level (none is planned) |
| Default | `Effective As Of Date` returns the selected date; with no selection, the active cutoff |
| Override | Single selection of any earlier date the profile allows; the measure also caps at the cutoff. Several dates, or a date the profile excludes, return blank (implemented §7.5) |
| Reset to default | A bookmark clears the As Of Date selection, which returns to the cutoff. The effective date is always displayed |
| Cutoff change | Inserted and approved in `config`, then model refresh; reports follow without republishing (validated, ASOF-03, [validation.md](validation.md) §9.9) |

## 9. DAX architecture

### 9.1 Measures

- All explicit measures live in `*Measures`, organized in display folders (§11).
- **Base measures** implement the approved KPIs ([metrics.md](metrics.md) §2) and contain no time logic: Net Sales, Standard Product Cost, Gross Profit, Gross Margin %, Orders, Units Sold, Active Customers, Active Consumers, Active Resellers.
- Non-additive metrics are recalculated over the complete evaluation window: ratios from totals, distinct counts never summed.
- Active Customers counts distinct type-qualified Customer Keys **with qualifying recorded sales**, never rows of `Dim_Customer`.
- Missing data returns blank; genuine zeros are preserved.
- Supporting measures: Effective As Of Date, window boundaries, comparison status and messages, display labels.

### 9.2 Calc_Comparison

One reusable calculation group. Its items apply only to measures listed in `Config_MetricCatalog`; other measures pass through unchanged.

| Item | Returns |
|---|---|
| CY | Base measure over the CY window of the selected period |
| PY | Base measure over the aligned PY window |
| Var | CY − PY (percentage points for Gross Margin %); blank when CY or PY is missing |
| Var % | (CY − PY) ÷ PY when PY > 0; blank otherwise; not applicable to Gross Margin % |
| Var Display, Var % Display | Text: formatted value, **N/A** or **N/M** (margin variance suffixed `pp`). Display only |
| Variance Direction | −1, 0, +1 using the metric's favorable direction, for conditional formatting |
| Comparison Status | Not available, Not meaningful or Comparable |
| Comparison Message | Applicable warnings (§10); blank when none |
| Trend CY, Trend PY, Trend PY Comparable, Trend Var, Trend Var %, Trend Comparison Message | The selected trend type by month: full prior-year context, variance on the comparable prior year (§7.6) |
| Trend Var Display, Trend Var % Display, Trend Variance Direction, Trend Comparison Status | Presentation items per trend point (§7.8) |

Numeric items stay numeric and blank when unavailable. Format strings cannot display text for blank values, so N/A and N/M come only from the display items. Variance format strings are driven by the metric catalog (§7.8).

**Implemented:** CY, PY, Var, Var % and the multiple-or-empty selection behavior (Milestone 3, §7.5); the display, direction, status and message items (Milestone 4, ordinals 4–8); the trend items (Milestone 5, ordinals 9–14) and trend presentation items (ordinals 15–18). Formats: §7.8.

With one calculation group, precedence does not arise now; it must be set explicitly if another calculation group is added.

### 9.3 Parameters and layouts

- `Param_ReportingPeriod` (default YTD), `Param_CalendarType` (default Fiscal), `Param_TrendType` (default Monthly CY vs PY), `Param_MatrixKPI` and `Param_TrendKPI` (default Net Sales, set by the report slicer).
- **Preferred executive matrix** (as built on Executive Overview): `Param_ReportingPeriod` on rows, `Calc_Comparison` CY, PY, Var, Var % on columns, KPI chosen with `Param_MatrixKPI`. Alternative orientations remain possible because periods are a column, comparisons are calculation items and KPIs are a field parameter.
- The matrix KPI and the trend KPI are **selected independently** (approved 2026-12-09; §7.7).
- The Reporting Period slicer must not filter the performance matrix or trends; this is set through report interactions.

### 9.4 Time windows

One centralized definition of CY and PY window start and end for (period, calendar type, effective date), implementing the approved hybrid alignment ([metrics.md](metrics.md) §5): 364 days for Daily and WTD; month-end to equivalent month-end for MTD, QTD, YTD, R12M and trends (leap-safe); equivalent elapsed dates for partial months. CY windows never extend past the effective date.

**DAX user-defined functions:** evaluated in Milestone 3 and **not adopted** (model functions need compatibility level 1702+; the model stays at 1606). The window logic is implemented as hidden helper measures (§7.5).

## 10. Comparability architecture

Business rules are in [metrics.md](metrics.md) §7–§8. **Policy: variance transparency** (2026-12-09): comparability conditions produce warnings only. Implemented in Milestone 4; validation in [validation.md](validation.md) §9.5.

| Component | Content |
|---|---|
| `config.SourceDataEvent` → `Config_SourceDataEvent` | Displaced reseller postings (recorded date, **suspected** attributable month, qualified status); internet composition change (2012-12-28, cause unverified) |
| `config.CoverageBoundary` → `Config_CoverageBoundary` | Accepted coverage start and end per channel; one active approved row per channel |
| `config.ComparisonRule` → `Config_ComparisonRule` | Rule code, test type, channel scope, period scope, calendar-type scope, metric scope, action, message, precedence, approval status. Only active, approved rules with action `Warn` are evaluated |
| `config.MetricCatalog` → `Config_MetricCatalog` | Per metric: variance unit, relative-variance support, favorable direction, inherent channel scope (`All`, `Internet`, `Reseller`), and sensitivity flags (can be affected by displaced postings; composition-sensitive) |
| `Calc_Comparison[Comparison Message]` | The single implementation of every rule test: one warning per line, de-duplicated, in precedence order; blank when none applies |
| `Calc_Comparison[Comparison Status]` | Mathematical status only: Not available → Not meaningful → Comparable |

**Rule tests** (a rule applies when its channel is in the effective selection and in the metric's channel scope, its period, calendar and metric scopes match, and its test is true):

| Test type | True when |
|---|---|
| ChannelPeriod, ChannelOnly | Always (the scopes decide) |
| DisplacedPosting | For an active event, the recorded date and the end of the suspected month fall on opposite sides of a CY or PY window boundary |
| Coverage | The CY or PY window starts before, or ends after, the channel's accepted coverage |
| Composition | The CY window reaches the change date and the PY window ends before it |
| PartialMonthChannel | The CY window does not end on a month-end (rule inactive) |

- **Channel scope** comes from the filter on `Dim_SalesChannel`, not from transaction rows or other dimensions (a Customer Type filter is not a channel selection). No filter means both channels.
- **Metric channel scope** comes from `Config_MetricCatalog[Metric Channel Scope]`: Active Consumers = `Internet`, Active Resellers = `Reseller`, all others `All`. A rule for a channel outside the metric's scope is ignored, whatever is selected. No metric name appears in the DAX.
- **No recalculation:** warning relevance is decided from windows and metadata. It does not recompute values under a hypothetical attribution, so a displaced-posting warning can appear where a filtered value would be unchanged.
- **Values are independent of warnings:** the CY, PY, Var and Var % items contain no rule logic.
- No historical date appears in the DAX: every date comes from the configuration tables.

**Configuration history.** `30_migrate_comparability_config.sql` approved the coverage boundaries and activated the rules (pending placeholder rows kept, inactive). `40_apply_warning_only_policy.sql` changed the four suppression rules to `Warn` and kept their previous definitions as inactive `_V1` rows. `50_add_metric_channel_scope.sql` added the metric channel scope.

## 11. Model organization

| Area | Standard |
|---|---|
| Display folders | Sales · Profitability · Volume · Customers · Customer Snapshot · Quota · Accounts · Account Snapshot · Account Bridge · Reporting Date · Display · Presentation · Internal. Business measures, including explicit `… CY` / `… PY` and `… Trend CY` variants, sit with their base measures; `Display`, `Presentation` and `Internal` hold hidden helpers only (since Step 32.3, §11.2) |
| Visibility | Keys, raw numeric columns, sort and sequence columns, and `Config_` tables hidden. Since Step 32.3 (§11.2), report-specific field parameters and presentation helper measures (tooltip text, colours, titles, labels) are hidden too; reusable parameters, `Calc_Comparison` and business measures stay visible |
| Sorting | Month and fiscal period by number; Reporting Period, Calendar Type and Trend Type by sort columns; Sales Channel by Sales Channel Key. Product category and territory attributes sort alphabetically (§7.4) |
| Descriptions | Every visible table, column and measure has a business description citing [metrics.md](metrics.md); profit measures state "standard-cost based"; monetary values carry no currency symbol or code |
| Model metadata | Model name `AdventureWorks Sales`; auto date/time off; implicit measures discouraged |
| Authoring | `powerbi-modeling-mcp`, serialized to TMDL; no hand-written TMDL |

**PBIP layout**

```
powerbi/
  AdventureWorks Sales.SemanticModel/   definition/ (TMDL), definition.pbism, diagramLayout.json (Model View, tracked since Step 32.4)
  Executive Overview.Report/            the multi-page report (original project name kept), byPath to ../AdventureWorks Sales.SemanticModel
  Executive Overview.pbip
```

Thin-report compatibility (live connection, field parameters, calculation group, report-level filters, bookmarks) is validated in milestone 5 ([validation.md](validation.md)).

### 11.1 Model audit and retention decisions (Step 32.1, 2026-12-13)

**Overriding principle:** preserve the validated, fully functioning report. Organization and governance work may change visibility and documentation; it does not remove, rename or rewrite model objects. Evidence: [validation.md](validation.md) §9.34. Accepted best-practice exceptions: [validation.md](validation.md) §10.

**Audit.** Measure Killer 3.0.2 scanned the live Desktop model (2026-12-13). Its inventory matches the committed TMDL exactly: 32 tables (7 `Config_`, 7 `Dim_`, 4 `Fact_`, 12 `Param_` of which 6 are field parameters, 5 calculated tables and 1 Power Query table, the `Calc_Comparison` calculation group and `*Measures`), 181 measures, 193 columns, 5 hierarchies, 14 relationships, 0 calculated columns. Measure Killer classified 45 objects as unused (5 measures, 35 columns, 5 hierarchies) and 18 as used only by unused objects; together about 1.7 MB of the 7.6 MB model.

**Decision (user, 2026-12-13): every model object is retained.** All 32 tables, 181 measures, 193 columns, 5 hierarchies and 14 relationships, all DAX and Power Query logic, and the current `Calc_Comparison` implementation stay unchanged. Step 32.2 (cleanup) is skipped: the largest verified saving, about 420 kB (5.5%), does not justify the implementation risk.

**Dependencies that static usage tools do not see.** Measure Killer reports usage from DAX and report bindings only. The review found these additional dependencies, which make a "used/unused" label insufficient on its own:

| Dependency | Objects | Consequence if removed |
|---|---|---|
| Measure names stored as data in `config.MetricCatalog` and matched through `SELECTEDMEASURENAME()` | Returning Accounts, Reactivated Accounts (`sql/config/84_add_reseller_metrics.sql`) | Orphaned catalog rows; the measures lose their `Calc_Comparison` eligibility |
| Power Query step | `Param_AsOfDate[Is Reporting Cutoff]` builds `As Of Label` ("Latest") | Refresh error or a wrong slicer label |
| Explicit column lists in every M partition (`Table.SelectColumns`, `Table.TransformColumnTypes`) | Every source-backed column | A column removal also needs an M edit |
| Approved design decisions | Five hierarchies (§7.4), `Dim_Date[Week End Date]` (future weekly reporting), `Dim_Date[Date Key]` (retained hidden), `*Measures[Placeholder]` (tooling-imposed) | Contradicts an approved decision |
| Documentation and validation | Net Sales per Account, Inactive Customers, Inactive Customer Share %, Days Since Last Order ([metrics.md](metrics.md)) | Documented, validated metrics disappear |

**Retained objects with no current report or DAX use.**

| Category | Objects | Reason |
|---|---|---|
| Business measures | Returning Accounts, Reactivated Accounts, Net Sales per Account, Net Sales per Account PY, Inactive Customer Share % (and Inactive Customers) | Registered or documented metrics; self-service and future use |
| Self-service attributes (visible) | Dim_Customer: Customer Name; Dim_Product: Class, Color, Model, Product Code, Product Line, Size, Style; Dim_Employee: Employee Role, Job Title, Manager Name; Dim_Order: Order Type; Dim_Date: Day of Month, Weekday, Is Month End, Week End Date; Fact_ResellerSnapshot: Last Order Date, Months Since Last Order | Meaningful descriptive attributes; absence from current visuals does not make them unnecessary |
| Hierarchies | Calendar, Fiscal, Product, Customer Geography, Sales Territory (and their level and sort columns) | Approved self-service drill paths |
| Governance metadata (hidden) | Config_MetricCatalog: Metric Role, Sort Order; Config_ReportingCutoff: Approved Date; Config_SourceDataEvent: Event Code; Fact_SalesQuota: Source Quota Date | Audit trail and configuration context; negligible size |
| Technical (hidden) | `*Measures[Placeholder]`, Dim_Date: Date Key, `Param_AsOfDate[Is Reporting Cutoff]` | Tooling, approved design, Power Query dependency |
| Verified removal candidates, retained by decision (hidden) | Fact_CustomerSnapshot: Days Since Last Order (316.5 kB), Orders To Date; Fact_ResellerSnapshot: Net Sales Prior T12M (96.2 kB); Fact_SalesQuota: Date Offset Days; Dim_Order: Is First Observed Order, Months Since Prior Order; Dim_Employee: Manager Employee Key; Param_AsOfDate: Is Month End | No DAX, sort, hierarchy, relationship or report dependency, about 420 kB in total. Kept because the saving does not justify the risk. Step 37 may reconsider them only with separate approval |

**Calc_Comparison "circular reference": not a defect.** Measure Killer labels the calculation group "Circular reference". The items call one another through `CALCULATE(…, 'Calc_Comparison'[Comparison] = "…")`, and that call graph is acyclic: CY and PY are the base items; Var, Var %, the Display, Direction and Status items, and the trend and legend items build on them. The only self-references are in the `formatStringDefinition` of `Var` and `Trend Var`, which evaluate their own item's value to build the percentage-point label. Evaluating a value never evaluates the format string, so no recursion occurs. The helper measures the items reference (window boundaries, trend points, selected-parameter measures) do not reference `Calc_Comparison`.

**Observations recorded, not acted on (candidates for Step 37, each needing separate approval):**
- `'*Measures'[Channel Trend Title]` contains an unused DAX variable (reported by Measure Killer). Not fixed by decision.
- `Fact_SalesQuota[Quota Quarter End]` is described as defining quarter completeness, but the quota measures derive completeness from `Quota Quarter Start`. The column and its description are unchanged.
- `Calc_Comparison[Comparison]` has no `sourceColumn` in TMDL (Measure Killer: "data columns must have a source column"). The model opens, refreshes and validates in Desktop, so this is a metadata-conformance question, not a functional defect.
- Report visuals use hard-coded brand hex colours (all from [report-design-standards.md](report-design-standards.md) §2) rather than theme colour references.
- `Param_AsOfDate[As Of Label]` is computed in Power Query; it could move to the SQL view.
- `Dim_Customer[Customer Name]` is the largest retained column (768 kB) and is a self-service attribute; revisit only if model size becomes a constraint.

### 11.2 Model object visibility (Step 32.3, 2026-12-13)

**Rule.** A field stays visible when a self-service author can use it meaningfully on its own; it is hidden when it exists only to serve a specific visual (selector for one visual, tooltip text, conditional-formatting colour, title, label). Hiding changes the field list only: existing visuals, slicers, filters, bookmarks, tooltips, conditional formatting and DAX keep working (this report already binds hidden fields, for example the locked report filter on `Param_AsOfDate[Executive Overview Selectable]`). Only `isHidden` changes; `isAvailableInMdx` is never changed for visibility. Evidence: [validation.md](validation.md) §9.35.

| Parameter table | Classification | Visibility |
|---|---|---|
| `Param_AsOfDate`, `Param_ReportingPeriod`, `Param_CalendarType`, `Param_TrendType` | Reusable business-facing parameters: they steer every time-windowed and trend measure | Visible |
| `Param_AccountBridge` | Business classification axis, used with the visible Account Bridge measures | Visible |
| `Calc_Comparison` | Core self-service comparison mechanism (CY, PY, variance, trends) | Visible |
| `Param_MatrixKPI`, `Param_TrendKPI`, `Param_ProductTrendKPI`, `Param_ChannelTrendKPI`, `Param_CustomerLifecycleMetric`, `Param_CustomerValueMetric` | Report-specific field parameters, each tied to one visual's design | **Hidden (Step 32.3)** |
| `Param_TrendContext` | Internal switch | Hidden (unchanged) |

**Measures hidden in Step 32.3 (69), all in `*Measures`; display folders unchanged:**
- Tooltip notes and comparability text (32): Net Sales, Gross Profit, Gross Margin %, Orders, Units Sold, Active Customers, Average Selling Price, Gross Profit per Unit, Average Order Value, Active Consumers, New Customers, Returning Customers, Returning Customer Share %, Orders per Active Customer, Net Sales per Active Customer Tooltip Notes; Matrix Tooltip Notes; Trend Tooltip Basis; Comparability, Product, Channel, Customer and Reseller Comparability Notes and Indicator (10); Quota Notes; Quota Quarter Notes; Account Bridge Notes; Customer Value Group Notes; Lifecycle Cell Notes.
- Conditional-formatting colours (23): the Variance Color measures for Net Sales, Gross Profit, Gross Margin %, Orders, Units Sold, Active Customers, Average Selling Price, Gross Profit per Unit, Average Order Value, Active Consumers, New Customers, Returning Customers, Returning Customer Share %, Orders per Active Customer, Net Sales per Active Customer, Active Resellers, New Accounts and Quota Attainment %; Net Sales Change Color; Profit Value Color; At-Risk Accounts Change Color; Quota Attainment CY Color; Lifecycle Heatmap Color.
- Visual titles (6): Matrix, Trend, Reporting Context, Period Comparison, Product Trend and Channel Trend Title.
- Context and labels (3): Customer Snapshot Context, Reseller Snapshot Context, Quota Coverage Label.
- Text variance displays (3): Net Sales Variance, Net Sales Variance %, Gross Margin % Change.
- Matrix-only duplicates (2): Lifecycle Net Sales, Lifecycle Gross Profit (equal to the Observed measures; dynamic K/M formats).

**Kept visible by decision:** Selected Reporting Period, Selected Calendar Type and Selected Trend Type (useful in self-service titles); Product Status and Quota Quarter Status (business labels); every numeric business measure, including the explicit `… CY` / `… PY` and `… Trend CY` measures. Columns: no change; no surrogate key, sort helper or field-parameter Fields column is visible, and the visible fact columns are business attributes.

**Result:** 18 visible and 14 hidden tables; 85 visible and 96 hidden measures.

**Display folders (Step 32.3, approved 2026-12-13).** The 26 measures still visible in `Presentation` moved next to their base measures, using existing folders only. `Presentation` now holds hidden presentation helpers only (57 measures, 0 visible). No other measure's folder changed.

| Folder | Measures moved from `Presentation` |
|---|---|
| Sales (4) | Net Sales CY, Net Sales PY, Average Order Value CY, Product Status |
| Profitability (2) | Gross Profit CY, Gross Margin % CY |
| Volume (1) | Orders CY |
| Customers (14) | Active Consumers CY / PY, New Customers CY / PY, Returning Customer Share % CY / PY, Net Sales per Active Customer CY / PY, Active Consumers Trend CY, New Customers Trend CY, Returning Customers Trend CY, Customer Mix Share %, Customer Mix Month Total, Active Resellers CY (kept with its base measure, not in Accounts) |
| Quota (5) | Sales Quota CY, Quota-Eligible Sales CY, Quota Attainment % CY, Quota Variance CY, Quota Quarter Status |

Display folders affect the field list only; report bindings reference table and measure names.

### 11.3 Model View (Step 32.4, 2026-12-13)

**One comprehensive layout.** The default **All tables** layout holds all 32 tables, arranged manually in Desktop and accepted by the user. No subject-area layouts are created. Placement follows the 14 relationships (all many-to-one, single direction, active, unchanged):
- Fact_Sales' own dimensions (Date, Sales Channel, Product, Order) form the left column.
- Fact_SalesQuota sits at the top between Dim_Date and Dim_Employee, with Fact_Sales below it.
- The shared dimensions (Employee, Customer, Territory) form the next column, with Fact_CustomerSnapshot between Customer and Territory and Fact_ResellerSnapshot beyond them.
- The 21 disconnected tables are grouped on the right: `*Measures`, `Calc_Comparison` and the `Config_` tables in one column, the `Param_` tables in the next.

**`diagramLayout.json` is tracked in Git** (decision 2026-12-13). It holds only table names, lineage tags, positions, sizes, collapsed state and view options: no paths, user names, hosts or credentials. It preserves the layout for anyone who opens the PBIP in Desktop; GitHub viewers see only JSON, so the portfolio includes a Model View screenshot, `assets/screenshots/enterprise-model.png` (captured and accepted in Step 32.6, 2026-12-13). Limitations:
- Microsoft does not support external editing of this file: it is changed only by Desktop.
- Desktop regenerates a default layout if the file is missing.
- Nodes are matched by table name and lineage tag, so renaming a table may lose its position.
- Older Desktop builds may not read newer layout options.

### 11.4 Report filter governance (Step 32.5, 2026-12-13)

**Inventory.** The report has 75 filters, all authored: 1 report filter, 2 page filters, 70 visual filters on the analytical pages and 2 on tooltip pages. Every filter is hidden in reading view; only the report filter is also locked. Classification:

| Class | Filters | Visibility |
|---|---|---|
| Technical implementation | Report: `Param_AsOfDate[Executive Overview Selectable]` = true (approved month-ends). 66 `Calc_Comparison[Comparison]` filters (61 cards and matrices, 3 trend lines, 2 tooltip pages) select the comparison columns or series. The Business Type slicer excludes "Not applicable" | Hidden |
| Required business scope | Page: `Dim_SalesChannel[Sales Channel]` = Reseller (Reseller & Sales Force Analytics) and = Internet (Customer Analytics) | Hidden |
| Visual analytical logic | Top 5 and Bottom 5 products (TopN by the ranking measures); `[Quota Quarter In Trailing Window]` = 1; Bridge Step excludes Unchanged; Trend Type fixed to Trailing 12 Months on two Customer Analytics charts | Hidden |
| Consumer-controlled or redundant with slicers | None. Viewers control analysis only through slicers and the Reset Filters bookmarks | — |

**Decision (approved 2026-12-13).** The Filters pane is hidden report-wide for consumers: `report.json` `objects.outspacePane` `visible = false`, with `expanded = false` retained. The pane offered viewers no visible filter, only the default filter cards for a selected visual's fields; ad-hoc filters there would combine with the hidden filters and would not be cleared by Reset Filters, which applies only to its target visuals. Filter conditions, visibility and locking, slicers, bookmarks and visual interactions are unchanged. Locking the hidden filters was not adopted: a hidden filter is already unavailable to viewers.

The property is the report-level `outspacePane` object's `visible` boolean (Desktop 2.160.1233.0 defines `expanded` and `visible`); authors still see the pane in Desktop editing. The setting is report-wide and cannot vary by page. Reading-view confirmation in the Power BI Service is a Step 36 publication validation item.

### 11.5 Report navigation and About page (Step 33, 2026-12-13)

**Decision (approved 2026-12-13).** The About page ([specs/about.md](specs/about.md)) is a **hidden** informational page, not a sixth navigator tab. The native page navigators list only the five analytical pages. Each analytical page has a native information button at the far right of the header that navigates to About, and About keeps the navigator so viewers can return to any analytical page. Executive Overview remains the opening page.

| Element | Setting |
|---|---|
| About page | `page.json` `visibility = HiddenInViewMode`; last in `pageOrder`; 46 native shapes, text boxes and header copies; no data, filters, bookmarks or interactions |
| Page navigators (six) | 272, 8, 1264 × 32 (was 1304); padding 4; Segoe UI Semibold 10 pt; `pages.showHiddenPages = false` and `pages.showTooltipPages = false`, set explicitly |
| Information buttons (five) | `actionButton` with the built-in `information` icon, 1544, 8, 32 × 32; action `PageNavigation` to the About page; tooltip "About" |

**Why not six tabs.** With About as a sixth visible tab, the 1304 px navigator wrapped into two rows with a scrollbar on every page; padding 2 and a 9 pt font did not fix it.

**Why explicit page visibility.** Hiding the About page alone did not remove it from the navigator: with the `pages` properties unset, Desktop still listed it. Setting both flags to `false` resolved it. Do not rely on navigator defaults. Details: [validation.md](validation.md) §9.39.

**Authorship.** The page credits Anthony Riccio, Business Intelligence Developer, with designing and directing the project (business requirements, solution architecture, data modeling decisions, reporting standards and functional acceptance testing). It states that ChatGPT and Claude Code supported solution planning, technical implementation, documentation and quality assurance within a human-directed workflow.

No semantic model, SQL, DAX, filter or bookmark changed.

### 11.6 Service remediation and current inventory (Steps 36.3.3–36.3.6, 2026-12-14)

**Why.** In the Power BI Service the comparison tables under the KPI values could be resized and selected, and the Quota Attainment matrix exceeded the query memory limit. Each KPI is now one native card with reference labels bound to named measures ([report-design-standards.md](report-design-standards.md) §6, [metrics.md](metrics.md) §10.2–10.3). Quota Attainment uses its own single-pass measures: card queries take under 0.8 s and 93 MB locally, where the old quota matrix failed at 1,331 MB ([validation.md](validation.md) §9.46–9.47).

**Current inventory** (supersedes the counts of §11.1, §11.2 and §11.4, which record those steps):

| Model object | Count |
|---|---|
| Tables | 33 (19 visible, 14 hidden) |
| Measures | 248: 89 visible, 159 hidden; 55 of the hidden ones in `KPI Comparison` |
| Columns · relationships · hierarchies · calculation items | 197 · 14 · 5 · 23 |

**Step 36.3.8 changes** (2026-12-15; [validation.md](validation.md) §9.51): new hidden measure `Purchase Frequency Window` (tooltip). `Observed Customers`, `Observed Net Sales to Date`, `Observed Gross Profit to Date`, `Lifecycle Heatmap Color` and `Lifecycle Cell Notes` read the `Param_PurchaseFrequency` group (Orders To Date at the snapshot) for the Recency by Frequency matrix; `Lifecycle Net Sales` and `Lifecycle Gross Profit` lost their K/M dynamic format (now `#,0`). The matrix columns changed from `Fact_CustomerSnapshot[Frequency Band]` to `Param_PurchaseFrequency[Purchase Frequency]`; the old column and its sort column remain. Counts: measures 247 -> 248 (159 hidden); tables, columns, relationships, hierarchies, calculation items, pages and visuals unchanged. Report: matrix and chart positions swapped, Sales Channel textbox radius, bar padding on two charts.

**Step 36.3.7 additions** (2026-12-15; [validation.md](validation.md) §9.50): table `Param_PurchaseFrequency` (calculated `DATATABLE`, disconnected: group label, sort, min and max orders); measures `Purchase Frequency Customers`, `Purchase Frequency Share %`, `Purchase Frequency Net Sales`, `Purchase Frequency Net Sales per Customer` (Customers folder, visible); `Territory Net Sales Change`, `Territory Net Sales Change Color`, `Customer Concentration Subtitle`, `Recency by Frequency Subtitle`, `Account Status Subtitle` (hidden). `Account Value Tier Notes` gained the definitions line. No object was removed: the Customer Mix and top-N contributor measures stay in the model.

| Report object | Count |
|---|---|
| Pages | 40: five analytical, About (hidden), 34 tooltip pages |
| Visuals on analytical pages and About | 207: Executive Overview 32, Product 31, Channel & Territory 30, Customer 38, Reseller 28, About 48 |
| Visuals on tooltip pages | 68 |
| Native KPI cards | 30 |
| Filters | 17: 1 report, 2 page, 12 visual on analytical pages, 2 on tooltip pages (the 59 comparison filters of the old cards and tables are gone; the Reseller period slicer has one) |

**Interaction and period rules.** Local selectors filter only their own visual ([report-design-standards.md](report-design-standards.md) §12). The Reseller page offers MTD, QTD, YTD and R12M in its own, unsynchronized slicer (§5). Five hierarchy visuals show drill icons; every other visual header stays hidden (§1). They open at their top level, and Reset Filters returns them there (report-design-standards §2).

**Technical debt and limitations.** The quota rules exist twice (base and card measures). `Account Value Tier Notes` repeats the tier limits of `config.ResellerThreshold` as text. The comparison tables' model objects are all retained, including those no card uses. The portfolio screenshots were recaptured on 2026-12-15 and show the native cards; the Model View screenshot and `diagramLayout.json` still show 32 tables (§11.7).

### 11.7 Publication and hosting (Steps 36.4–36.6.1, 2026-12-15)

**Public report.** [Interactive Power BI report](https://app.powerbi.com/view?r=eyJrIjoiNzc2ZTVkZTMtZDI4OC00ZmZhLWJmNmYtNjRlMTY5ZjUyY2ZlIiwidCI6IjBlYjM1ODE2LWZiZTItNGEzYy1iNjlkLTMwNTkwZjYxMDk1YiJ9) (Power BI Publish to web; no sign-in required). The link is public by design: it carries a resource key and the tenant identifier, and anyone who has it can view the report. Public embed settings were not changed in Step 36.6.1.

**Hosting approach.** The semantic model is an Import model published as a static snapshot of `AdventureWorks_Reporting`. The reporting cutoff is a fixed historical date (2013-11-30, [metrics.md](metrics.md) §4) held in `config.ReportingCutoff`, not derived from the system date, so the data and every default view are stable. **No scheduled refresh is required** and none is documented as configured; a data change needs a deliberate refresh and republication. Row-level security does not apply to Publish to web.

**Acceptance evidence** (user-reported results, [validation.md](validation.md) §9.53): anonymous public validation 16 of 16 and final heatmap Service validation 7 of 7, both 2026-12-15. They were not re-executed in Step 36.6.1.

**Known limitations and technical debt after publication.**
- `Param_PurchaseFrequency` (calculated `DATATABLE`, Step 36.3.7) is not in `diagramLayout.json` (32 nodes) or in `assets/screenshots/enterprise-model.png`. `diagramLayout.json` is changed only by Desktop, and a Desktop save was out of scope, so the image was kept; the README says so. Refresh both at the next intentional Desktop save.
- The data cache (`.pbi/cache.abf`, git-ignored) predates the calculated table; Desktop shows its "needs refresh" banner on open. Data still queries.
- The Microsoft base theme redistribution terms remain unverified (accepted residual risk, [validation.md](validation.md) §9.44).
- GitHub secret-scanning alert status was confirmed by the report owner on 2026-12-15 (0 open, 0 closed; "No secrets found"), which does not by itself establish that the full-history scan completed ([validation.md](validation.md) §9.55).
- Step 37 items (§13) are unchanged and not started.

## 12. Implementation history and roadmap

The record of how the solution was built (milestones 1–15) and what remains planned (16–18). Counts and status notes within it describe the state at that milestone.

Milestones 1–6 delivered Executive Overview; milestone 7 onward adds pages to the same report. Each milestone needs its gate to pass before the next starts, and each commit needs approval.

| # | Milestone | Depends on | Approval gate | Validation checkpoint |
|---|---|---|---|---|
| 1 | **SQL reporting layer:** create `AdventureWorks_Reporting` and schemas; `config` tables and seed data; `vw_` views; key validation | This architecture | **Separate authorization** to create the database and deploy objects | G1: source vs reporting counts, grain, keys, integrity, date continuity, SQL baselines |
| 2 | **Core model:** PBIP, Power Query parameters, tables, relationships, base measures, model settings | G1 | Scope approval | G2: model counts, integrity, base-KPI reconciliation to original warehouse tables, folding, refresh and VertiPaq baselines |
| 3 | **Reporting date and time intelligence:** `Param_` tables, effective date, window logic, `Calc_Comparison` CY, PY, Var, Var %; UDF evaluation | G2 | Scope approval | G3: all KPIs × periods × CY/PY × calendar types; boundaries, leap year, weekday alignment, default and override |
| 4 | **Comparability:** coverage, events, rules, warning messages, status, display items (warning-only policy) | G3; coverage boundaries approved; displaced-posting KPI validation complete | Approval of coverage boundaries and the warning-only policy | G4: every warning, channel scope, unchanged variances, blank versus zero, N/A and N/M |
| 5 | **Trends, field parameters, formatting, organization:** trend items, KPI selectors, dynamic formats, folders, descriptions, best-practice analysis, validation-only thin report (not published) | G4 | Scope approval | G5: trends, field parameter and thin-report compatibility, BPA findings resolved or justified, DAX performance (including optimization of the comparability items, [validation.md](validation.md) §9.5) |
| 6 | **Executive Overview report**, including on-report presentation of comparability warnings | G5 | Wireframe and theme approval | Specification acceptance checks. **Complete (2026-12-10)** |

| 7 | **Product Performance page**, page navigation, two per-unit metrics | 6 | Proposal approval | New functionality only ([validation.md](validation.md) §9.12) |
| 8 | **Channel & Territory Performance page**, Average Order Value | 7 | Design approval (2026-12-11) | New functionality only ([validation.md](validation.md) §9.16) |
| 9 | **Customer Analytics page** (Internet consumers, B2C). **Complete (2026-12-12):** 28.1 SQL foundation; 28.2 model, measures, field parameters and warnings; 28.3 page; 28.4a–g refinements; 28.5 final validation | 8 | Design approval (2026-12-11); separate SQL deployment authorization (given for 28.1 and 28.2) | 28.1: [validation.md](validation.md) §9.20; 28.2: §9.21; 28.3–28.4: §9.21a–§9.24; 28.5: §9.25 |
| 10 | **Reseller & Sales Force Analytics page** (B2B reseller accounts, sales force). **Complete (2026-12-13)** | 9 | Design approval (2026-12-12) | [validation.md](validation.md) §9.26–§9.30 |
| 11 | **Order & Fulfillment Analytics page**. **[Deferred] (2026-12-13):** feasibility review found no meaningful operational variation (discovery §14) | 10 | Feasibility review (Step 30.1); deferral approved (Step 30.2) | Profiling: [data-discovery.md](data-discovery.md) §14 |
| 12 | **Corporate Branding & Visual Consistency** across the five pages (Step 31): corporate identity and header (31.2), report-wide visual consistency and tooltip alignment (31.3), final visual validation and portfolio screenshots (31.4). **Complete (2026-12-13)** | 10 | Scope approval per step | [validation.md](validation.md) §9.31–§9.33; final visual validation 10 of 10 |
| 13 | **Semantic Model Organization & Governance** (Step 32; renamed 2026-12-13 from Semantic Model Cleanup & Organization). **Complete (2026-12-13).** 32.1 Measure Killer audit and dependency review: **complete (2026-12-13)**, §11.1. 32.2 unused column and measure cleanup: **skipped (2026-12-13)**; the potential saving of about 420 kB does not justify the implementation risk, and every model object is retained (§11.1). 32.3 model object visibility and measure display folders: **complete (2026-12-13)**, §11.2; Desktop functional validation passed 35 of 35. 32.4 Model View layout and organization: **complete (2026-12-13)**, §11.3; one comprehensive layout, `diagramLayout.json` tracked. 32.5 report filter visibility and governance: **implemented and offline validated (2026-12-13)**, §11.4; Filters pane hidden for consumers, all 75 filters unchanged. 32.6 regression validation and Git checkpoint: **complete (2026-12-13)**; manual Desktop validation passed 7 of 7 checks, final integrity checks passed, and the Model View screenshot was captured (`assets/screenshots/enterprise-model.png`). Scope: preserve the validated report; no object removals or renames and no DAX, Power Query, relationship or calculation group changes; best-practice findings are not remediated only to improve tool ratings ([validation.md](validation.md) §10); optional technical improvements are deferred to Step 37. Confirming the hidden Filters pane in Service reading view moves to Step 36. Precedes the About page | 12 | Scope approval per sub-step | [validation.md](validation.md) §9.34–§9.38 |
| 14 | **About Page & Portfolio Authorship** (Step 33). **Complete (2026-12-13):** hidden About page, information buttons on the five analytical pages, navigator 1264 px with hidden and tooltip pages explicitly excluded (§11.5); manual acceptance passed | 13 | Design approval (2026-12-13); revised navigation approved (2026-12-13) | [validation.md](validation.md) §9.39 |
| 15 | **Final Portfolio Documentation** (Step 34). **Complete (2026-12-14):** README and technical documentation refined; six report screenshots replaced | 14 | Scope approval | [validation.md](validation.md) §9.40 |
| 16 | **Public GitHub Repository Preparation** (Step 35). **Complete (2026-12-14)**, with one security follow-up open. 35.1 publication readiness audit and 35.2 repository cleanup and licensing: **complete (2026-12-14)**. 35.3 professional identity and portfolio links (verified GitHub and LinkedIn links on the About page and in the README): **complete (2026-12-14)**. 35.4 final publication readiness check: **complete (2026-12-14)**, no publication blocker found. 35.5 public release: **complete (2026-12-14)**; the repository is public with secret scanning and push protection enabled. **Follow-up:** GitHub's full history secret scan was still in progress at release. Nothing was yet published to the Power BI Service (Step 36 followed on 2026-12-15, row 17) | 15 | Explicit approval before any public release | [validation.md](validation.md) §9.41–§9.45 |
| 17 | **Power BI Service Publication** (Step 36) | 16 | Explicit approval before publishing | **Publication complete (2026-12-15).** Private Service publication and testing (36.3–36.4), Service remediation (§11.6), Publish to web (36.5) with anonymous public validation 16 of 16 and final heatmap Service validation 7 of 7 (user-reported; [validation.md](validation.md) §9.53). 36.6.1 final screenshots, documentation and GitHub synchronization: [validation.md](validation.md) §9.54 and §11.7. 36.6.3 final project closure: **complete (2026-12-15)**, portfolio launch date 2026-12-15 ([validation.md](validation.md) §9.55). **Step 36 is closed** |
| 18 | **Performance Optimization & Technical Debt** (Step 37). Includes the optional observations deferred from Step 32.1 (§11.1); none is approved for implementation | 17 | Scope approval | [Pending] |

**Approved report roadmap (2026-12-11, revised 2026-12-13):** 1 Executive Overview (complete), 2 Product Performance (complete), 3 Channel & Territory Performance (complete), 4 Customer Analytics (complete 2026-12-12), 5 Reseller & Sales Force Analytics (complete 2026-12-13). Order & Fulfillment Analytics is **deferred** (2026-12-13, discovery §14). Corporate Branding & Visual Consistency is **complete** (2026-12-13); Step 32, Semantic Model Organization & Governance, is **complete** (2026-12-13; 32.2 skipped); Step 33, About Page & Portfolio Authorship, is **complete** (2026-12-13); Step 34, Final Portfolio Documentation, is **complete** (2026-12-14); Step 35, Public GitHub Release, is **complete** (2026-12-14; GitHub's full history secret scan is an open follow-up, [validation.md](validation.md) §9.45). **Step 36, Power BI Service Publication, is complete and closed (2026-12-15; portfolio launch date 2026-12-15, [validation.md](validation.md) §9.55)**; Step 37 remains deferred and optional (milestone 18 above). Phase 2 Manufacturing & Production Analytics remains a deferred candidate (§2). The standalone Internet Sales Performance and Reseller Sales Performance pages are **eliminated** because they overlap the existing pages; their deferred decisions (§13) move to the pages that now need them.

Milestone 9 final state (validated 2026-12-12): **28 tables, 133 measures, 8 relationships.** Customer flow measures (Active, New, Returning, shares and per-customer ratios) run on `Fact_Sales` through `Dim_Order` and use `Calc_Comparison`; trend measures (`… Trend CY`) feed the monthly charts. Point-in-time measures read `Fact_CustomerSnapshot`, which relates only to `Dim_Customer` and `Dim_SalesTerritory`. The snapshot is therefore isolated from `Dim_Date`, Reporting Period, Calendar Type and the calculation items, and evaluates one snapshot date, the effective As Of Date. Presentation measures added for the page: KPI variance colours and tooltip notes, `Customer Value Group Notes`, `Lifecycle Cell Notes`, `Lifecycle Heatmap Color` (with hidden `Lifecycle Selected Value`), `Customer Mix Share %` / `Customer Mix Month Total`, and `Lifecycle Net Sales` / `Lifecycle Gross Profit`. The last two equal the Observed measures and carry dynamic K/M format strings for the matrix. Field parameters: `Param_CustomerLifecycleMetric`, `Param_CustomerValueMetric`. Development lessons from this page: [report-design-standards.md](report-design-standards.md) §14.

Milestone 7 added: `config.MetricCatalog` rows for Average Selling Price and Gross Profit per Unit (`sql/config/60_add_product_metrics.sql`); those two measures, Net Sales Change, Net Sales Share % and Product Status; hidden helpers for change validity and product ranking; presentation measures for the page; and `Param_ProductTrendKPI`. Existing measures, calculation items and relationships are unchanged.

Milestone 6 added display-only objects: presentation measures (`Presentation` folder: variance colors, tooltip text, Net Sales comparison values) and the calculation items `Variance`, `Variance %`, `Current Year` and `Prior Year`. No metric definition changed.

## 13. Open and resolved technical decisions

### Open or deferred

| Item | Status |
|---|---|
| Provisional metric configuration | `config.MetricCatalog`: Standard Product Cost favorable direction = Neutral; `IsCompositionSensitive` NULL (undetermined) for Active Consumers, Active Resellers and the metrics outside the approved list, so they receive no composition warning. `config.ReportingCutoff`: approved date 2026-12-08 (the date the policy was committed). `FormatString` values are no longer provisional (approved with G5C, §7.8) |
| Partial-month R12M boundaries | **[Deferred]**: no current page allows partial months |
| Active Consumers composition warning eligibility | **[Deferred]** to Step 37: the flag is undetermined, so no composition warning applies |
| Three stale DAX self-check expectations | **[Deferred]** to Step 37 ([validation.md](validation.md) §9.25) |
| *Net Sales by Region* scrolls (Channel & Territory Performance) | **[Deferred]** to Step 37: two of ten regions are hidden until scrolled, although the page specification expects all ten to fit |
| *Top Product Sales Gains and Declines* scrolls (Product Performance) | **[Deferred]** to Step 37: one bar is hidden until scrolled |

Configuration in force: the `PARTIAL_MONTH_RESELLER` rule is inactive. All active rules warn and none suppresses (§10).

### Resolved

| Item | Status | Resolved by |
|---|---|---|
| Order Key encoding | **Resolved:** parity encoding approved; source-side checks passed. View-level KEY-02 passed at G1 | G1 |
| Customer Key parity encoding | **Resolved:** identity and collision checks passed. View-level KEY-03 passed at G1 | G1 |
| `NA` territory member treatment | **Resolved:** excluded; KEY-04c re-verified the exclusion at G1 | G1 |
| Accepted coverage boundaries per channel | **Resolved (2026-12-09):** approved and configured ([metrics.md](metrics.md) §8) | Done |
| Metrics affected by displaced postings | **Resolved (2026-12-09):** criterion is any genuine change; flags validated and configured ([validation.md](validation.md) §9.4) | Done |
| DAX user-defined functions | **Resolved (2026-12-09):** not adopted; requires compatibility level 1702+, model stays at 1606; hidden helper measures used (§7.5) | G3 |
| `*Measures` table name | **Resolved (2026-12-09):** accepted by the modeling tools, DAX (`'*Measures'`), TMDL export (file `%2AMeasures.tmdl`), PBIP reload and Desktop | G2 |
| Matrix KPI and trend metric: shared or independent selection | **Resolved (2026-12-09):** independent, two field parameters (§7.7) | G5B |
| Date selection for Customer Analytics and Reseller & Sales Force | **Resolved:** both use the Executive Overview month-end profile. The standalone Reseller and Internet Sales pages were eliminated (2026-12-11) | Page design |

## 14. Limitations to carry into implementation

- **Reseller dates reflect month-end posting** (discovery §11.1), with four displaced 2011 postings (§11.6).
- **Internet order composition changed** from 2012-12-28; the cause is not established (§11.2). Do not present order growth as equivalent underlying business growth without validation.
- **Reseller Gross Profit is negative** in the default period (−17,874 for FY2014 P01–P05) and is reported as calculated.
- **Currency is unconfirmed** (§11.3).
- **Completeness cannot be verified** (§11.5).
- **Daily and WTD variances that include Reseller are shown with a warning.** They compare very few recorded posting dates and can be large or erratic.
- **Warnings are advisory.** Variances are shown for suspected displaced postings, coverage and composition cases; a report must display `Comparison Message` wherever it shows those variances (Milestone 6).
- **Fulfillment dates and freight are not operational measures.** Due and ship dates are fixed offsets of the order date, and freight is a fixed 2.5% of Net Sales. This is observed in every row; the generating rule is inferred, not documented. Ship date is not a delivery date (discovery §14).
- **Sample data:** findings describe a fictional business.
