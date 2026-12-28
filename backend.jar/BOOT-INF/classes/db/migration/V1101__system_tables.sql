-- V1101: gateway system tables: cache versions and job locks. There is no configuration
-- table: configuration lives in application.yml.
-- Owned by the gateway alone (nothing lives outside schema sny).

CREATE TABLE sny.cacheVersion (
    cacheName      VARCHAR(48)   NOT NULL CONSTRAINT PK_cacheVersion PRIMARY KEY,
    versionNumber  BIGINT        NOT NULL CONSTRAINT DF_cacheVersion_versionNumber DEFAULT 1,
    changedAt      DATETIME2(3)  NOT NULL CONSTRAINT DF_cacheVersion_changedAt DEFAULT SYSUTCDATETIME(),
    changedBy      NVARCHAR(128) NULL,
    reason         NVARCHAR(500) NULL,
    createdAt      DATETIME2(3)  NOT NULL CONSTRAINT DF_cacheVersion_createdAt DEFAULT SYSUTCDATETIME()
);

CREATE TABLE sny.jobLock (
    jobName      VARCHAR(64)   NOT NULL CONSTRAINT PK_jobLock PRIMARY KEY,
    lockedUntil  DATETIME2(3)  NOT NULL CONSTRAINT DF_jobLock_lockedUntil DEFAULT '2000-01-01',
    lockedBy     NVARCHAR(128) NULL,
    lastRunAt    DATETIME2(3)  NULL,
    lastResult   NVARCHAR(500) NULL,
    createdAt    DATETIME2(3)  NOT NULL CONSTRAINT DF_jobLock_createdAt DEFAULT SYSUTCDATETIME(),
    updatedAt    DATETIME2(3)  NOT NULL CONSTRAINT DF_jobLock_updatedAt DEFAULT SYSUTCDATETIME()
);
