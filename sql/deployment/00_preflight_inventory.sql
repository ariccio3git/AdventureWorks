/*
  00_preflight_inventory.sql
  PURPOSE  Read-only inventory before any deployment. Reports which databases and
           objects exist, so a deployment reviewer can see what would be created or
           changed. Makes no changes.
  CONTEXT  Any database (run from master). Windows Authentication.
  RUN      sqlcmd -S localhost -E -C -b -i sql/deployment/00_preflight_inventory.sql
*/
SET NOCOUNT ON;

SELECT name AS [Database], state_desc AS [State], compatibility_level AS [Compat], collation_name AS [Collation]
FROM sys.databases
WHERE name IN (N'AdventureWorks_Reporting', N'AdventureWorksDW2025', N'AdventureWorks2025')
ORDER BY name;

SELECT IS_SRVROLEMEMBER(N'dbcreator') AS [Has dbcreator (needed only to create the database)];

IF DB_ID(N'AdventureWorks_Reporting') IS NULL
    SELECT N'AdventureWorks_Reporting does not exist: first deployment, nothing to inventory.' AS [Status];
ELSE
    EXEC (N'
        SELECT s.name AS [Schema], o.name AS [Object], o.type_desc AS [Type], o.create_date, o.modify_date
        FROM AdventureWorks_Reporting.sys.objects AS o
        JOIN AdventureWorks_Reporting.sys.schemas AS s ON s.schema_id = o.schema_id
        WHERE s.name IN (N''reporting'', N''config'') AND o.is_ms_shipped = 0
        ORDER BY s.name, o.type_desc, o.name;');
