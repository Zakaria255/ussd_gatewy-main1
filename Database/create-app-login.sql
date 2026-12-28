-- ============================================================================================================
-- The least-privilege application login of Snapyool (SNY_DB_USER). Run once per server as an administrator, after
-- create-database.sql:
--   sqlcmd -S localhost -E -I -b -v DATABASE_NAME="SNAPYOOL" APP_LOGIN="snapyool_app"
--          APP_PASSWORD="<a strong password>" -i create-app-login.sql
-- Then SNY_DB_USER=<the login> and SNY_DB_PASSWORD=<the same password>.
--
-- The application login may only EXECUTE the procedures (and use the table types) of schema sny. It has no right on
-- any table, so a leaked connection string can only do what the procedures allow.
-- Running it again resets the password to the value given and applies the grant again.
-- ============================================================================================================
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'$(APP_LOGIN)')
    CREATE LOGIN [$(APP_LOGIN)] WITH PASSWORD = N'$(APP_PASSWORD)', CHECK_POLICY = ON,
        DEFAULT_DATABASE = [$(DATABASE_NAME)];
ELSE
    ALTER LOGIN [$(APP_LOGIN)] WITH PASSWORD = N'$(APP_PASSWORD)';
GO
USE [$(DATABASE_NAME)];
GO
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'$(APP_LOGIN)')
    CREATE USER [$(APP_LOGIN)] FOR LOGIN [$(APP_LOGIN)];
GO
-- never a member of a role that would grant table rights
IF IS_ROLEMEMBER('db_owner', N'$(APP_LOGIN)') = 1 ALTER ROLE db_owner DROP MEMBER [$(APP_LOGIN)];
IF IS_ROLEMEMBER('db_datareader', N'$(APP_LOGIN)') = 1 ALTER ROLE db_datareader DROP MEMBER [$(APP_LOGIN)];
IF IS_ROLEMEMBER('db_datawriter', N'$(APP_LOGIN)') = 1 ALTER ROLE db_datawriter DROP MEMBER [$(APP_LOGIN)];
GO
ALTER USER [$(APP_LOGIN)] WITH DEFAULT_SCHEMA = sny;
GO
-- EXECUTE on the schema covers every sny procedure and every sny table type.
GRANT EXECUTE ON SCHEMA::sny TO [$(APP_LOGIN)];
GO
