-- ============================================================================================================
-- The database of Snapyool. Run once per server as an administrator, before the two login scripts:
--   sqlcmd -S localhost -E -I -b -v DATABASE_NAME="SNAPYOOL" -i create-database.sql
--
-- Creates the database when it is missing, turns on READ_COMMITTED_SNAPSHOT (readers see the last committed row
-- instead of waiting on writers, which the parallel sign-in and job paths rely on) and creates the empty schema sny,
-- owned by dbo. The migration login then fills the schema at the first start; it needs no right to create schemas.
-- Running it again changes nothing.
-- ============================================================================================================
IF DB_ID(N'$(DATABASE_NAME)') IS NULL
    CREATE DATABASE [$(DATABASE_NAME)];
GO
IF EXISTS (SELECT 1 FROM sys.databases WHERE name = N'$(DATABASE_NAME)' AND is_read_committed_snapshot_on = 0)
    ALTER DATABASE [$(DATABASE_NAME)] SET READ_COMMITTED_SNAPSHOT ON WITH ROLLBACK IMMEDIATE;
GO
USE [$(DATABASE_NAME)];
GO
IF SCHEMA_ID(N'sny') IS NULL
    EXEC (N'CREATE SCHEMA sny AUTHORIZATION dbo');
GO
