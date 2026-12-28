-- V1100: schema sny of Snapyool; nothing of Snapyool lives outside it.
-- Flyway creates the schema before this migration runs (create-schemas: true, so that its own history table
-- sny.flyway_schema_history can be created first); the owner it gets is the migration login. The schema is handed to
-- dbo here, so its procedures and tables have one owner and the application login needs EXECUTE only.
-- create-database.sql creates the schema owned by dbo beforehand, so this is then a no-op. A change of owner drops
-- the grants on the schema: run both login scripts again after a start that created the schema.
IF EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'sny' AND principal_id <> USER_ID('dbo'))
    ALTER AUTHORIZATION ON SCHEMA::sny TO dbo;
