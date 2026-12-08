# Phase 1 Architecture

Architecture decisions and open design questions for the Phase 1 reporting solution.

**Where things live**

| Topic | Document |
|---|---|
| Source structure, data quality, evidence and SQL | [data-discovery.md](data-discovery.md) (§ references below point there) |
| Metric definitions, calendar, dates, periods, variance and comparability rules | [metrics.md](metrics.md) |
| Executive Overview report behavior | [specs/executive-overview.md](specs/executive-overview.md) |
| Architecture decisions | This document |

Where an older statement in the discovery document differs from this document, [metrics.md](metrics.md) or the report specification, the newer documents govern.

## 1. Data sources

| Decision | Rationale |
|---|---|
| `AdventureWorksDW2025` is the primary reporting source | Dimensional structure with consistent core sales data (§7) |
| `AdventureWorks2025` is reserved for Phase 2 analytics engineering and ETL | Keeps Phase 1 focused on reporting. Date alignment between the two is not assumed |
| Both original databases are preserved unchanged | They are the reference for reconciliation |

## 2. Scope

**In scope:** sales and standard-cost profitability, orders and units, customers (consumers and resellers), products and categories, sales channels, sales territories, historical and prior-year performance.

| Deferred | Supporting limitation |
|---|---|
| Sales quotas and targets | Reseller reps only; to Q3 2013; 2011 quarter labels displaced (§6) |
| Finance and budgets | Budget ends November 2011; revenue accounts do not match sales in a plain sum (§9) |
| Inventory | Negative balances and carried-forward values (§7) |
| Employee analytics | Reseller reps only; `CurrentFlag` unreliable (§7) |

## 3. Decisions

| Decision | Rationale |
|---|---|
| One shared enterprise semantic model serving multiple purpose-built thin reports | Consistent definitions; each report offers only what its data supports |
| A daily Date dimension and daily transaction detail in the shared model; date selection granularity is set by each report | Month-end reports and daily reporting share one model. Reseller posting dates favor month-end date selection; internet data supports daily selection (§11.7) |
| Comparison safeguards are centralized in the shared semantic model | Every report applies the same rules |
| PBIP format under source control | Reviewable model and report changes |
| No views or other objects in either source database | Preserves both originals |
| A SQL reporting layer only where justified; if so, consider a separate `AdventureWorks_Reporting` database | Not created now; creating it needs explicit approval |
| The reporting cutoff is one centrally maintained, approved value; measures never contain the date | The source cannot verify completeness (§11.5). Supersedes the earlier idea of deriving it from the latest transactions |
| Keep all source transactions; never redistribute or silently exclude them | Reported results must trace to source, including negative profit and date anomalies |
| Derive fiscal and week attributes from the date | Source `FiscalYear` is defective (§4) |
| Analyze territory by the sales fact's territory key | Matches customer and reseller geography (§5) |
| Independent SQL-to-DAX reconciliation | Evidence that measures are correct |
| Consistent enterprise theme and design standards | Reports read as one product |

## 4. Report roadmap

Only **Executive Overview** is an immediate development priority.

| Order | Report | Date selection | Reporting periods |
|---|---|---|---|
| 1 | Executive Overview | Month-end | Daily, WTD, MTD, QTD, YTD, R12M |
| 2 | Internet Sales Performance | Daily, partial months supported | Daily, WTD, MTD, QTD, YTD, R12M |
| 3 | Reseller Sales Performance | Month-end | Daily, WTD, MTD, QTD, YTD, R12M |
| 4 | Customer Analytics | Not yet defined | Not yet defined |
| 5 | Product Performance | Not yet defined | Not yet defined |
| 6 | Channel & Territory Performance | Not yet defined | Not yet defined |

## 5. Next phase: semantic model design

To be evaluated and approved before anything is built. **None of these is decided.**

| Topic | Starting points |
|---|---|
| Combined or separate sales fact tables | Compatibility findings in §11.4; channel + order + line is a safe combined key |
| Fact grain and dimensional architecture | Both facts are at order-line grain (§3). In-scope candidates: Date, Product with subcategory and category, SalesTerritory, Customer, Reseller; Geography, Promotion and Currency to be assessed. Geography and territory form two paths (§5) |
| Consumer and reseller modeling | Separate key spaces, no versions, no link between them; Active Customers spans both |
| SQL reporting layer versus Power Query | Fiscal and week attributes must be derived; no objects in source databases |
| Date dimensions and reporting configuration | Approved cutoff and earliest date; multiple date roles per fact; month-end and daily date selection from one model |
| Reusable DAX time intelligence | Six periods across the shared model, 364-day and month-end alignment, full-PY context versus comparable PY |
| Calculation groups and alternatives | Period × metric × comparison combinations; ratios and distinct counts |
| Coverage and comparison safeguards | How to implement [metrics.md](metrics.md) §4, §5 and §8 centrally: variance suppression, warnings and metric-specific comparability rules |
| Scalability and validation | About 121,000 sales lines today; SQL baselines in the discovery appendix |

Also to settle during design:
- Where the approved cutoff is maintained, and whether a sanity check against loaded data is wanted. Any check must never set the cutoff or imply completeness.
- Proposed and open items in [metrics.md](metrics.md) and the report specification.
- For the future reports: earliest selectable dates, and partial-month R12M boundaries for Internet Sales Performance.
- Storage mode and the PBIP folder layout under `powerbi/`.
- Theme and visual design standards.

Before building, validate grain, keys and relationships for the chosen tables, as `CLAUDE.md` requires. Use the installed `powerbi-authoring` skills.

## 6. Limitations to carry into design

- **Reseller dates reflect month-end posting** (§11.1), with four displaced 2011 postings (§11.6).
- **Internet order composition changed** from 2012-12-28; the cause is not established (§11.2). Do not present order growth as equivalent underlying business growth without validation.
- **Reseller Gross Profit is negative** in the default period (−17,874 for FY2014 P01–P05) and is reported as calculated.
- **Currency is unconfirmed** (§11.3).
- **Completeness cannot be verified** (§11.5).
- **Sample data:** findings describe a fictional business.
