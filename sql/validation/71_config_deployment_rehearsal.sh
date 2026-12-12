#!/usr/bin/env bash
# 71_config_deployment_rehearsal.sh
# Rehearses a FRESH configuration deployment (10, 20, 30, 40, 50, 60, 70, 80, 81, 82, 83, 84, 85, every migration twice) using
# session temp tables in tempdb, so no database or persistent object is created, then proves 30, 40, 50 and 82 refuse
# an unexpected state. Coverage extended 2026-12-11 (Step 28.2); temp tables do not enforce foreign keys (SQL Server
# skips them with a warning), which the real deployment does.
# Run from the repository root:  bash sql/validation/71_config_deployment_rehearsal.sh <output-dir>
set -euo pipefail
out="$1"
work="$out/rehearsal_work"
mkdir -p "$work"

to_temp() {
  sed -e "s/OBJECT_ID(N'config\./OBJECT_ID(N'tempdb..#/g" \
      -e "s/COL_LENGTH(N'config\./COL_LENGTH(N'tempdb..#/g" \
      -e 's/Bounds are in config\./Bounds are in config~/g' \
      -e 's/config\./#/g' \
      -e 's/Bounds are in config~/Bounds are in config./g' \
      -e 's/USE \[AdventureWorks_Reporting\];/USE tempdb;/' \
      -e "s/N'AdventureWorks_Reporting'/N'tempdb'/g" "$1"
  printf '\nGO\n'
}
# sqlcmd reads forward-slash absolute paths such as /Users as switches, so run inside $work with bare file names.
run() { (cd "$work" && sqlcmd -S localhost -E -C -I -W -s "|" -d tempdb "$@"); }

# 1. Fresh deployment with every migration applied twice, then state dump
{ to_temp sql/config/10_create_config_tables.sql
  to_temp sql/config/20_seed_config_data.sql
  to_temp sql/config/30_migrate_comparability_config.sql
  to_temp sql/config/40_apply_warning_only_policy.sql
  to_temp sql/config/30_migrate_comparability_config.sql
  to_temp sql/config/40_apply_warning_only_policy.sql
  to_temp sql/config/50_add_metric_channel_scope.sql
  to_temp sql/config/50_add_metric_channel_scope.sql
  for s in 60_add_product_metrics 70_add_order_value_metric 80_create_customer_threshold 81_add_customer_metrics 82_add_customer_warnings 83_create_reseller_threshold 84_add_reseller_metrics 85_add_reseller_warnings; do
    to_temp "sql/config/$s.sql"
    to_temp "sql/config/$s.sql"
  done
} > "$work/fresh_deploy.sql"
to_temp sql/validation/70_config_state.sql > "$work/state.sql"
cat "$work/fresh_deploy.sql" "$work/state.sql" > "$work/fresh.sql"
run -b -i fresh.sql -o fresh_rehearsal.txt
cp "$work/fresh_rehearsal.txt" "$out/"

# 2. Negative test: tamper one rule after the seed; 30 must fail and change nothing
{ to_temp sql/config/10_create_config_tables.sql
  to_temp sql/config/20_seed_config_data.sql
  printf "UPDATE #ComparisonRule SET Notes = N'unexpected edit' WHERE RuleCode = 'DISPLACED_POSTING';\nGO\n"
  to_temp sql/config/30_migrate_comparability_config.sql
  printf "SELECT CONCAT('after refused migration: coverage rows ', (SELECT COUNT(*) FROM #CoverageBoundary), ', active coverage ', (SELECT COUNT(*) FROM #CoverageBoundary WHERE IsActive = 1), ', rules ', (SELECT COUNT(*) FROM #ComparisonRule), ', flags set ', (SELECT COUNT(IsDisplacedPostingAffected) FROM #MetricCatalog));\nGO\n"
} > "$work/negative.sql"
run -i negative.sql -o negative_test.txt
cp "$work/negative_test.txt" "$out/"

# 3. Negative test for 40: tamper one message after 30; 40 must fail and change nothing
{ to_temp sql/config/10_create_config_tables.sql
  to_temp sql/config/20_seed_config_data.sql
  to_temp sql/config/30_migrate_comparability_config.sql
  printf "UPDATE #ComparisonRule SET Message = N'unexpected edit' WHERE RuleCode = 'DISPLACED_POSTING';\nGO\n"
  to_temp sql/config/40_apply_warning_only_policy.sql
  printf "SELECT CONCAT('after refused policy change: rules ', COUNT(*), ', suppress rules ', SUM(CASE WHEN Action = 'Suppress' THEN 1 ELSE 0 END)) FROM #ComparisonRule;\nGO\n"
} > "$work/negative40.sql"
run -i negative40.sql -o negative_test_40.txt
cp "$work/negative_test_40.txt" "$out/"

# 4. Negative test for 50: set an unapproved scope after 50; a re-run must fail and change nothing
{ to_temp sql/config/10_create_config_tables.sql
  to_temp sql/config/20_seed_config_data.sql
  to_temp sql/config/50_add_metric_channel_scope.sql
  printf "UPDATE #MetricCatalog SET MetricChannelScope = 'Internet' WHERE MetricCode = 'NET_SALES';
UPDATE #MetricCatalog SET MetricChannelScope = 'All' WHERE MetricCode = 'ACTIVE_CONSUMERS';
GO
"
  to_temp sql/config/50_add_metric_channel_scope.sql
  printf "SELECT CONCAT('after refused scope change: Active Consumers ', MAX(CASE WHEN MetricCode = 'ACTIVE_CONSUMERS' THEN MetricChannelScope END), ', Net Sales ', MAX(CASE WHEN MetricCode = 'NET_SALES' THEN MetricChannelScope END)) FROM #MetricCatalog;
GO
"
} > "$work/negative50.sql"
run -i negative50.sql -o negative_test_50.txt
cp "$work/negative_test_50.txt" "$out/"
# Generated scripts are left in $work for inspection.

# 5. Negative test for 82: an unexpected metric on a customer warning; a re-run must fail and change nothing
{ to_temp sql/config/10_create_config_tables.sql
  to_temp sql/config/20_seed_config_data.sql
  to_temp sql/config/50_add_metric_channel_scope.sql
  to_temp sql/config/81_add_customer_metrics.sql
  to_temp sql/config/82_add_customer_warnings.sql
  printf "INSERT INTO #ComparisonRuleMetric (RuleCode, MetricCode) VALUES ('CUSTOMER_FIRST_OBSERVED', 'NET_SALES');\nGO\n"
  to_temp sql/config/82_add_customer_warnings.sql
  printf "SELECT CONCAT('after refused customer warnings re-run: rules ', (SELECT COUNT(*) FROM #ComparisonRule), ', rule metrics ', (SELECT COUNT(*) FROM #ComparisonRuleMetric), ', conditions ', (SELECT COUNT(*) FROM #ComparisonRuleCondition));\nGO\n"
} > "$work/negative82.sql"
run -i negative82.sql -o negative_test_82.txt
cp "$work/negative_test_82.txt" "$out/"
