# Deployment runbook

**Status: deployed to local `localhost` on 2026-12-09 (authorized); G1 passed, see [docs/validation.md](../../docs/validation.md) section 9.1.** Any further deployment to a different server or environment needs separate authorization ([CLAUDE.md](../../CLAUDE.md)).

**Context:** local SQL Server `localhost`, Windows Authentication, run from the repository root. Scripts only create objects in `AdventureWorks_Reporting`; they only `SELECT` from `AdventureWorksDW2025`.

| Step | Script | Context | Effect |
|---|---|---|---|
| 0 | `sql/deployment/00_preflight_inventory.sql` | any | Read-only inventory of existing objects |
| 1 | `sql/deployment/01_create_database.sql` | master | Creates the database only if absent |
| 2 | `sql/deployment/02_create_schemas.sql` | reporting DB | Creates `reporting`, `config` if absent |
| 3 | `sql/config/10_create_config_tables.sql` | reporting DB | Creates six `config` tables if absent |
| 4 | `sql/config/20_seed_config_data.sql` | reporting DB | Inserts approved seed rows if absent (no updates, no deletes) |
| 4b | `sql/config/30_migrate_comparability_config.sql` | reporting DB | Applies the approved comparability configuration (2026-12-09): inserts and guarded updates in one transaction; no change when already applied |
| 4c | `sql/config/40_apply_warning_only_policy.sql` | reporting DB | Changes the suppression rules to warnings; keeps previous definitions as inactive `_V1` rows; no change when already applied |
| 4d | `sql/config/50_add_metric_channel_scope.sql` | reporting DB | Adds the metric channel scope (Active Consumers = Internet, Active Resellers = Reseller, others = All); no change when already applied |
| 4e | `sql/config/60_add_product_metrics.sql` | reporting DB | Inserts the Average Selling Price and Gross Profit per Unit metric rows (2026-12-10); no change when already applied |
| 4f | `sql/config/70_add_order_value_metric.sql` | reporting DB | Inserts the Average Order Value metric row (2026-12-11); no change when already applied |
| 4g | `sql/config/80_create_customer_threshold.sql` | reporting DB | Creates `config.CustomerThreshold` if absent and inserts the approved recency, frequency and inactivity rows (2026-12-11); no change when already applied |
| 4h | `sql/config/81_add_customer_metrics.sql` | reporting DB | Inserts the five Customer Analytics metric rows (2026-12-11); no change when already applied |
| 4i | `sql/config/82_add_customer_warnings.sql` | reporting DB | Creates `config.ComparisonRuleMetric` and `config.ComparisonRuleCondition` if absent (child tables that narrow a rule to listed metrics and date conditions; a rule without child rows is unrestricted) and inserts three Customer Analytics warning rules (2026-12-11); no change when already applied. **Deploy together with the model from Step 28.2 or later:** an older model ignores the child tables and would show these three messages on every Internet metric |
| 4j | `sql/config/83_create_reseller_threshold.sql` | reporting DB | Creates `config.ResellerAccountThreshold` if absent and inserts the approved status, reactivation, trend and value-tier rows (2026-12-12); no change when already applied |
| 4k | `sql/config/84_add_reseller_metrics.sql` | reporting DB | Inserts the seven reseller account and quota metric rows (2026-12-12); no change when already applied |
| 4l | `sql/config/85_add_reseller_warnings.sql` | reporting DB | Inserts two Reseller warning rules narrowed to those metrics (2026-12-12); no change when already applied. Depends on 4i and 4k |
| 5 | `sql/reporting/vw_Dim_Date.sql`, `vw_Dim_Product`, `vw_Dim_SalesChannel`, `vw_Dim_SalesTerritory`, `vw_Dim_Customer`, `vw_Fact_Sales` | reporting DB | `CREATE OR ALTER VIEW` |
| 6 | `sql/reporting/vw_Param_AsOfDate.sql` | reporting DB | `CREATE OR ALTER VIEW` (depends on `vw_Dim_Date` and `config`) |
| 6b | `sql/reporting/vw_Dim_Order.sql`, then `vw_Fact_CustomerSnapshot.sql` | reporting DB | `CREATE OR ALTER VIEW` (Customer Analytics, 2026-12-11; depend on `config.CustomerThreshold`; the snapshot also on `vw_Dim_Date`, the active cutoff and Internet coverage) |
| 6c | `sql/reporting/vw_Dim_Employee.sql`, `vw_Fact_SalesQuota.sql`, `vw_Fact_ResellerSnapshot.sql` | reporting DB | `CREATE OR ALTER VIEW` (Reseller & Sales Force, 2026-12-12; the snapshot depends on `config.ResellerAccountThreshold`, `vw_Dim_Date`, the active cutoff and Reseller coverage). `vw_Fact_Sales` and `vw_Dim_Order` (steps 5, 6b) gain appended columns; `vw_Dim_Order` now also needs step 4j |
| 7 | `sql/validation/10_reporting_validation.sql`, then `20_performance_baseline.sql` | reporting DB | Read-only gate G1 checks |
| 7b | `sql/validation/100_customer_foundation_validation.sql` | reporting DB | Read-only Customer Analytics SQL checks (CA-*) |
| 7c | `sql/validation/110_reseller_foundation_validation.sql`, then `111_reseller_boundary_tests.sh` | reporting DB / tempdb | Read-only Reseller & Sales Force SQL checks (RS-*) and synthetic boundary cases (RB-*) |

`sqlcmd -S localhost -E -C -b -I -i sql/deployment/deploy_all.sql` runs steps 1–6c (including 4b to 4l) in order and stops at the first error. **Always pass `-I`** (QUOTED_IDENTIFIER ON): `sqlcmd` defaults to OFF, which filtered indexes and views reject. The scripts also set it themselves.

## Test-only scripts (not part of deployment)

Two scripts in `sql/config/` exist only for validation test ASOF-03 ([docs/validation.md](../../docs/validation.md) section 9.9). `deploy_all.sql` does not run them, and they are not a deployment step.

| Script | Effect |
|---|---|
| `90_asof03_apply_temporary_cutoff.sql` | Marks the approved 2013-11-30 cutoff row inactive and superseded, and inserts a temporary active cutoff of 2013-10-31. Runs only if 2013-11-30 is the single active, approved cutoff |
| `91_asof03_restore_cutoff.sql` | Reactivates the 2013-11-30 row and keeps the temporary row as superseded history. Runs only if the temporary row is active |

**Warning:** both scripts change the active reporting cutoff. After the next refresh, every report date follows it. Each run needs explicit approval, `90` must always be followed by `91`, and the model must be refreshed after each.

## After changing configuration data
The model loads the `config` tables by import. After any change to `config.MetricCatalog`, rules, events, coverage boundaries or the reporting cutoff (for example a new metric row), run a **full refresh** of the model in Power BI Desktop (Refresh, not only reopening the project: a reopened project can hold the previous data). Before the refresh, a new metric is not eligible for the comparison calculation group and shows unmodified, all-history values with identical CY, PY and variance cells. Published datasets need a dataset refresh as well.

## Safety properties
- Every script after step 1 starts with `USE [AdventureWorks_Reporting]`, then verifies `DB_NAME()`. On a mismatch it raises an error and sets `NOEXEC ON`, so no later batch runs. In SSMS, reconnect after such a failure.
- No script contains `DROP`, `TRUNCATE`, `DELETE` or `MERGE`. Tables and schemas are created only if absent; seed rows are inserted only if their natural key is absent. Only migration scripts (steps 4b, 4c, 4d) contain `UPDATE`, and only for rows still in their expected prior state.
- **Upgrading an existing deployment:** run steps 3, 4, 4b to 4l, then the views (5, 6, 6b, 6c). A fresh deployment runs the same scripts, so both reach the same configuration (rehearsal: `sql/validation/71_config_deployment_rehearsal.sh`, which covers steps 3 to 4l, every migration twice, plus refusal tests for 4b, 4c, 4d and 4i).
- Step 2 stops if the database already holds user objects outside the planned inventory. Step 4 stops if an existing config row with a seed key differs in any value, or an active cutoff differs from the seed (conflicts are reported, never overwritten or ignored). The seed is the initial seed: it tolerates the changes made by steps 4b to 4d, which verify them themselves; any other later config change (for example a new cutoff) makes a re-run report a conflict by design.
- `vw_Fact_Sales` extracts the Order Key only from an order number that is exactly `SO` + 5 digits; any other value (wrong prefix or length, non-digits, NULL) raises a conversion error naming the value, so a refresh cannot silently produce a wrong key.
- A change to an existing table or to configuration data is a new reviewed script (for example, a new cutoff is an `INSERT` plus a documented deactivation of the previous row), never an edit to these.
- Views use `CREATE OR ALTER` only; run step 0 first to see which views already exist and will be replaced.
- Source databases are referenced through three-part names in `SELECT` only.
