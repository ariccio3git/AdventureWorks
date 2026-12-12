/*
  deploy_all.sql  (sqlcmd mode: uses :r and :on error)
  Runs the complete deployment in dependency order. Stops at the first error.
  RUN FROM THE REPOSITORY ROOT, only after explicit authorization:
      sqlcmd -S localhost -E -C -b -I -i sql/deployment/deploy_all.sql
  Prerequisite: sql/deployment/00_preflight_inventory.sql reviewed.
  After deployment run the validation scripts (sql/validation/).
*/
:on error exit
:r sql/deployment/01_create_database.sql
:r sql/deployment/02_create_schemas.sql
:r sql/config/10_create_config_tables.sql
:r sql/config/20_seed_config_data.sql
:r sql/config/30_migrate_comparability_config.sql
:r sql/config/40_apply_warning_only_policy.sql
:r sql/config/50_add_metric_channel_scope.sql
:r sql/config/60_add_product_metrics.sql
:r sql/config/70_add_order_value_metric.sql
:r sql/config/80_create_customer_threshold.sql
:r sql/config/81_add_customer_metrics.sql
:r sql/config/82_add_customer_warnings.sql
:r sql/config/83_create_reseller_threshold.sql
:r sql/config/84_add_reseller_metrics.sql
:r sql/config/85_add_reseller_warnings.sql
:r sql/reporting/vw_Dim_Date.sql
:r sql/reporting/vw_Dim_Product.sql
:r sql/reporting/vw_Dim_SalesChannel.sql
:r sql/reporting/vw_Dim_SalesTerritory.sql
:r sql/reporting/vw_Dim_Customer.sql
:r sql/reporting/vw_Fact_Sales.sql
:r sql/reporting/vw_Param_AsOfDate.sql
:r sql/reporting/vw_Dim_Order.sql
:r sql/reporting/vw_Fact_CustomerSnapshot.sql
:r sql/reporting/vw_Dim_Employee.sql
:r sql/reporting/vw_Fact_SalesQuota.sql
:r sql/reporting/vw_Fact_ResellerSnapshot.sql
