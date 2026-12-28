-- ============================================================================================================
-- The migration login of Snapyool (SNY_FLYWAY_USER). Run once per server as an administrator, after
-- create-database.sql:
--   sqlcmd -S localhost -E -I -b -v DATABASE_NAME="SNAPYOOL" MIGRATION_LOGIN="snapyool_migrator"
--          MIGRATION_PASSWORD="<a strong password>" -i create-migration-login.sql
-- Then SNY_FLYWAY_USER=<the login> and SNY_FLYWAY_PASSWORD=<the same password>.
--
-- At every start the backend uses this login to bring schema sny up to date (tables, types, views, functions and
-- procedures). It gets exactly that: the CREATE rights for those object kinds and CONTROL on schema sny only, no
-- server role and no right outside the schema. The running application never uses it.
-- Running it again resets the password to the value given and applies the grants again.
-- ============================================================================================================
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'$(MIGRATION_LOGIN)')
    CREATE LOGIN [$(MIGRATION_LOGIN)] WITH PASSWORD = N'$(MIGRATION_PASSWORD)', CHECK_POLICY = ON,
        DEFAULT_DATABASE = [$(DATABASE_NAME)];
ELSE
    ALTER LOGIN [$(MIGRATION_LOGIN)] WITH PASSWORD = N'$(MIGRATION_PASSWORD)';
GO
USE [$(DATABASE_NAME)];
GO
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'$(MIGRATION_LOGIN)')
    CREATE USER [$(MIGRATION_LOGIN)] FOR LOGIN [$(MIGRATION_LOGIN)];
GO
ALTER USER [$(MIGRATION_LOGIN)] WITH DEFAULT_SCHEMA = sny;
GO
GRANT CREATE TABLE, CREATE TYPE, CREATE VIEW, CREATE FUNCTION, CREATE PROCEDURE TO [$(MIGRATION_LOGIN)];
GRANT CONTROL ON SCHEMA::sny TO [$(MIGRATION_LOGIN)];
GO
