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
| 5 | `sql/reporting/vw_Dim_Date.sql`, `vw_Dim_Product`, `vw_Dim_SalesChannel`, `vw_Dim_SalesTerritory`, `vw_Dim_Customer`, `vw_Fact_Sales` | reporting DB | `CREATE OR ALTER VIEW` |
| 6 | `sql/reporting/vw_Param_AsOfDate.sql` | reporting DB | `CREATE OR ALTER VIEW` (depends on `vw_Dim_Date` and `config`) |
| 7 | `sql/validation/10_reporting_validation.sql`, then `20_performance_baseline.sql` | reporting DB | Read-only gate G1 checks |

`sqlcmd -S localhost -E -C -b -I -i sql/deployment/deploy_all.sql` runs steps 1–6 in order and stops at the first error. **Always pass `-I`** (QUOTED_IDENTIFIER ON): `sqlcmd` defaults to OFF, which filtered indexes and views reject. The scripts also set it themselves.

## Safety properties
- Every script after step 1 starts with `USE [AdventureWorks_Reporting]`, then verifies `DB_NAME()`. On a mismatch it raises an error and sets `NOEXEC ON`, so no later batch runs. In SSMS, reconnect after such a failure.
- No script contains `DROP`, `TRUNCATE`, `DELETE`, `UPDATE` or `MERGE`. Tables and schemas are created only if absent; seed rows are inserted only if their natural key is absent.
- Step 2 stops if the database already holds user objects outside the planned inventory. Step 4 stops if an existing config row with a seed key differs in any value, or an active cutoff differs from the seed (conflicts are reported, never overwritten or ignored). The seed is the initial seed: after a later approved config change, re-running it reports a conflict by design.
- `vw_Fact_Sales` extracts the Order Key only from an order number that is exactly `SO` + 5 digits; any other value (wrong prefix or length, non-digits, NULL) raises a conversion error naming the value, so a refresh cannot silently produce a wrong key.
- A change to an existing table or to configuration data is a new reviewed script (for example, a new cutoff is an `INSERT` plus a documented deactivation of the previous row), never an edit to these.
- Views use `CREATE OR ALTER` only; run step 0 first to see which views already exist and will be replaced.
- Source databases are referenced through three-part names in `SELECT` only.
