/*
  01_create_database.sql
  PURPOSE  Create AdventureWorks_Reporting ONLY if it does not exist. Never drops,
           alters or touches an existing database.
  CONTEXT  master. Requires CREATE ANY DATABASE (dbcreator/sysadmin).
  AUTHORIZATION REQUIRED before running (CLAUDE.md, Database Safety).
*/
SET NOCOUNT ON;
IF DB_ID(N'AdventureWorks_Reporting') IS NULL
BEGIN
    CREATE DATABASE [AdventureWorks_Reporting];
    ALTER DATABASE [AdventureWorks_Reporting] SET RECOVERY SIMPLE;  -- views plus small config tables; applied only to the new database
    PRINT N'Created AdventureWorks_Reporting.';
END
ELSE
    PRINT N'AdventureWorks_Reporting already exists: no action taken.';
GO
