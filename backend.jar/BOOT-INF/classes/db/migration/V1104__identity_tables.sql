-- V1104: gateway identity: clients, logins, cashier phones and device sessions.
-- sny.device carries its identity, binding and heartbeat columns here; its USSD columns and sny.devicePayinProvider
-- arrive in V1202 with the sny.provider table they reference.
-- Secrets are never stored in clear: BCrypt passwords, SHA-256 hex refresh tokens.

CREATE TABLE sny.client (
    id                       BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_client PRIMARY KEY,
    code                     VARCHAR(32)    NOT NULL,
    name                     NVARCHAR(128)  NOT NULL,
    isActive                 BIT            NOT NULL CONSTRAINT DF_client_isActive DEFAULT 1,
    callbackUrl              NVARCHAR(500)  NULL,
    callbackSecretEncrypted  VARCHAR(400)   NULL,
    callbackKeyVersion       INT            NULL,
    createdAt                DATETIME2(3)   NOT NULL CONSTRAINT DF_client_createdAt DEFAULT SYSUTCDATETIME(),
    createdBy                NVARCHAR(128)  NULL,
    updatedAt                DATETIME2(3)   NOT NULL CONSTRAINT DF_client_updatedAt DEFAULT SYSUTCDATETIME(),
    updatedBy                NVARCHAR(128)  NULL,
    rowVersion               INT            NOT NULL CONSTRAINT DF_client_rowVersion DEFAULT 1,
    CONSTRAINT UQ_client_code UNIQUE (code),
    CONSTRAINT CK_client_code CHECK (LEN(code) > 0 AND code COLLATE Latin1_General_BIN NOT LIKE '%[^A-Z0-9_]%')
);

CREATE TABLE sny.gatewayUser (
    id                 BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_gatewayUser PRIMARY KEY,
    userTypeCode       VARCHAR(32)    NOT NULL CONSTRAINT FK_gatewayUser_userTypeCode REFERENCES sny.userType (code),
    clientId           BIGINT         NULL CONSTRAINT FK_gatewayUser_clientId REFERENCES sny.client (id),
    username           VARCHAR(64)    NOT NULL,
    fullName           NVARCHAR(128)  NOT NULL,
    passwordHash       VARCHAR(100)   NOT NULL,
    passwordChangedAt  DATETIME2(3)   NOT NULL CONSTRAINT DF_gatewayUser_passwordChangedAt DEFAULT SYSUTCDATETIME(),
    isActive           BIT            NOT NULL CONSTRAINT DF_gatewayUser_isActive DEFAULT 1,
    failedLoginCount   INT            NOT NULL CONSTRAINT DF_gatewayUser_failedLoginCount DEFAULT 0,
    lockedUntil        DATETIME2(3)   NULL,
    sessionVersion     INT            NOT NULL CONSTRAINT DF_gatewayUser_sessionVersion DEFAULT 1,
    lastLoginAt        DATETIME2(3)   NULL,
    lastLoginIp        VARCHAR(64)    NULL,
    createdAt          DATETIME2(3)   NOT NULL CONSTRAINT DF_gatewayUser_createdAt DEFAULT SYSUTCDATETIME(),
    createdBy          NVARCHAR(128)  NULL,
    updatedAt          DATETIME2(3)   NOT NULL CONSTRAINT DF_gatewayUser_updatedAt DEFAULT SYSUTCDATETIME(),
    updatedBy          NVARCHAR(128)  NULL,
    rowVersion         INT            NOT NULL CONSTRAINT DF_gatewayUser_rowVersion DEFAULT 1,
    CONSTRAINT UQ_gatewayUser_username UNIQUE (username),
    CONSTRAINT CK_gatewayUser_username
        CHECK (LEN(username) >= 3 AND username COLLATE Latin1_General_BIN NOT LIKE '%[^a-z0-9._-]%'),
    -- an admin user belongs to no client; every other login belongs to exactly one
    CONSTRAINT CK_gatewayUser_client
        CHECK ((userTypeCode = 'ADMIN' AND clientId IS NULL) OR (userTypeCode <> 'ADMIN' AND clientId IS NOT NULL))
);
CREATE INDEX IX_gatewayUser_clientId_userTypeCode ON sny.gatewayUser (clientId, userTypeCode);

-- installId has a binary collation: the bound phone is compared exactly, letter case included.
CREATE TABLE sny.device (
    id              BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_device PRIMARY KEY,
    clientId        BIGINT         NOT NULL CONSTRAINT FK_device_clientId REFERENCES sny.client (id),
    gatewayUserId   BIGINT         NOT NULL CONSTRAINT FK_device_gatewayUserId REFERENCES sny.gatewayUser (id),
    deviceCode      VARCHAR(32)    NOT NULL,
    name            NVARCHAR(100)  NOT NULL,
    isActive        BIT            NOT NULL CONSTRAINT DF_device_isActive DEFAULT 1,
    installId       VARCHAR(64)    COLLATE Latin1_General_BIN2 NULL,
    boundAt         DATETIME2(3)   NULL,
    lastSeenAt      DATETIME2(3)   NULL,
    appVersion      VARCHAR(32)    NULL,
    batteryPercent  TINYINT        NULL,
    isUssdReady     BIT            NULL,
    isSmsReady      BIT            NULL,
    createdAt       DATETIME2(3)   NOT NULL CONSTRAINT DF_device_createdAt DEFAULT SYSUTCDATETIME(),
    createdBy       NVARCHAR(128)  NULL,
    updatedAt       DATETIME2(3)   NOT NULL CONSTRAINT DF_device_updatedAt DEFAULT SYSUTCDATETIME(),
    updatedBy       NVARCHAR(128)  NULL,
    rowVersion      INT            NOT NULL CONSTRAINT DF_device_rowVersion DEFAULT 1,
    CONSTRAINT UQ_device_gatewayUserId UNIQUE (gatewayUserId),
    CONSTRAINT UQ_device_deviceCode UNIQUE (deviceCode),
    CONSTRAINT CK_device_deviceCode
        CHECK (LEN(deviceCode) > 0 AND deviceCode COLLATE Latin1_General_BIN NOT LIKE '%[^A-Z0-9-]%')
);
CREATE INDEX IX_device_clientId ON sny.device (clientId);

CREATE TABLE sny.userSession (
    id                        BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_userSession PRIMARY KEY,
    gatewayUserId             BIGINT        NOT NULL CONSTRAINT FK_userSession_gatewayUserId REFERENCES sny.gatewayUser (id),
    deviceId                  BIGINT        NOT NULL CONSTRAINT FK_userSession_deviceId REFERENCES sny.device (id),
    refreshTokenHash          CHAR(64)      NOT NULL,
    previousRefreshTokenHash  CHAR(64)      NULL,
    sessionVersion            INT           NOT NULL,
    createdAt                 DATETIME2(3)  NOT NULL CONSTRAINT DF_userSession_createdAt DEFAULT SYSUTCDATETIME(),
    lastUsedAt                DATETIME2(3)  NOT NULL CONSTRAINT DF_userSession_lastUsedAt DEFAULT SYSUTCDATETIME(),
    absoluteExpiresAt         DATETIME2(3)  NOT NULL,
    revokedAt                 DATETIME2(3)  NULL,
    sessionRevokeReasonCode   VARCHAR(32)   NULL CONSTRAINT FK_userSession_sessionRevokeReasonCode REFERENCES sny.sessionRevokeReason (code),
    clientIp                  VARCHAR(64)   NULL,
    appVersion                VARCHAR(32)   NULL,
    CONSTRAINT UQ_userSession_refreshTokenHash UNIQUE (refreshTokenHash)
);
CREATE INDEX IX_userSession_gatewayUserId_revokedAt ON sny.userSession (gatewayUserId, revokedAt);
CREATE INDEX IX_userSession_previousRefreshTokenHash ON sny.userSession (previousRefreshTokenHash)
    WHERE previousRefreshTokenHash IS NOT NULL;
CREATE INDEX IX_userSession_absoluteExpiresAt ON sny.userSession (absoluteExpiresAt);
-- one live session per phone: the database refuses a second one even when two sign-ins race
CREATE UNIQUE INDEX UQ_userSession_deviceId_live ON sny.userSession (deviceId) WHERE revokedAt IS NULL;
