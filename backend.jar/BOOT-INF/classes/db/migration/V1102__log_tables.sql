-- V1102: gateway logs: one row per API call, one per outbound call, and the append-only
-- audit trail. API and outbound rows arrive in batches from LogWriter (table types below); audit rows are written one
-- by one inside the transaction of the change they describe.

CREATE TABLE sny.apiLog (
    id             BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_apiLog PRIMARY KEY,
    traceId        VARCHAR(64)    NULL,
    clientId       BIGINT         NULL,
    gatewayUserId  BIGINT         NULL,
    userTypeCode   VARCHAR(32)    NULL,
    deviceId       BIGINT         NULL,
    endpointId     VARCHAR(16)    NULL,
    httpMethod     VARCHAR(10)    NULL,
    path           NVARCHAR(500)  NULL,
    queryString    NVARCHAR(1000) NULL,
    statusCode     INT            NULL,
    durationMs     INT            NULL,
    clientIp       VARCHAR(64)    NULL,
    userAgent      NVARCHAR(300)  NULL,
    logLevel       VARCHAR(10)    NULL,
    requestBody    NVARCHAR(MAX)  NULL,
    responseBody   NVARCHAR(MAX)  NULL,
    errorCode      VARCHAR(48)    NULL,
    errorMessage   NVARCHAR(1000) NULL,
    stackTrace     NVARCHAR(4000) NULL,
    createdAt      DATETIME2(3)   NOT NULL CONSTRAINT DF_apiLog_createdAt DEFAULT SYSUTCDATETIME()
);
CREATE INDEX IX_apiLog_createdAt ON sny.apiLog (createdAt);
CREATE INDEX IX_apiLog_traceId ON sny.apiLog (traceId);
CREATE INDEX IX_apiLog_clientId_createdAt ON sny.apiLog (clientId, createdAt);
CREATE INDEX IX_apiLog_statusCode_createdAt ON sny.apiLog (statusCode, createdAt);

CREATE TABLE sny.outboundLog (
    id                  BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_outboundLog PRIMARY KEY,
    traceId             VARCHAR(64)    NULL,
    outboundSystemCode  VARCHAR(32)    NOT NULL CONSTRAINT CK_outboundLog_outboundSystemCode
                                           CHECK (outboundSystemCode IN ('CLIENT_CALLBACK', 'OTHER')),
    operation           VARCHAR(64)    NOT NULL,
    httpMethod          VARCHAR(10)    NULL,
    url                 NVARCHAR(1000) NULL,
    requestHeaders      NVARCHAR(2000) NULL,
    statusCode          INT            NULL,
    outcome             VARCHAR(16)    NOT NULL CONSTRAINT CK_outboundLog_outcome CHECK (outcome IN ('OK', 'FAIL', 'PENDING')),
    durationMs          INT            NULL,
    requestBody         NVARCHAR(MAX)  NULL,
    responseBody        NVARCHAR(MAX)  NULL,
    errorMessage        NVARCHAR(1000) NULL,
    createdAt           DATETIME2(3)   NOT NULL CONSTRAINT DF_outboundLog_createdAt DEFAULT SYSUTCDATETIME()
);
CREATE INDEX IX_outboundLog_createdAt ON sny.outboundLog (createdAt);
CREATE INDEX IX_outboundLog_outboundSystemCode_createdAt ON sny.outboundLog (outboundSystemCode, createdAt);

-- ANONYMOUS is the actor type of a failed sign-in with a username that does not exist.
CREATE TABLE sny.auditLog (
    id             BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_auditLog PRIMARY KEY,
    traceId        VARCHAR(64)    NULL,
    actorTypeCode  VARCHAR(16)    NOT NULL CONSTRAINT CK_auditLog_actorTypeCode
                                      CHECK (actorTypeCode IN ('ADMIN', 'SYSTEM', 'DEVICE', 'JOB', 'ANONYMOUS')),
    actor          NVARCHAR(128)  NOT NULL,
    clientId       BIGINT         NULL,
    action         VARCHAR(48)    NOT NULL,
    entityName     VARCHAR(64)    NOT NULL,
    entityId       NVARCHAR(64)   NULL,
    summary        NVARCHAR(1000) NOT NULL,
    reason         NVARCHAR(1000) NULL,
    beforeJson     NVARCHAR(MAX)  NULL,
    afterJson      NVARCHAR(MAX)  NULL,
    clientIp       VARCHAR(64)    NULL,
    createdAt      DATETIME2(3)   NOT NULL CONSTRAINT DF_auditLog_createdAt DEFAULT SYSUTCDATETIME()
);
CREATE INDEX IX_auditLog_createdAt ON sny.auditLog (createdAt);
CREATE INDEX IX_auditLog_entity ON sny.auditLog (entityName, entityId, createdAt);
CREATE INDEX IX_auditLog_clientId_createdAt ON sny.auditLog (clientId, createdAt);
CREATE INDEX IX_auditLog_action_createdAt ON sny.auditLog (action, createdAt);
GO

CREATE TYPE sny.API_LOG_TVP AS TABLE (
    traceId        VARCHAR(64)    NULL,
    clientId       BIGINT         NULL,
    gatewayUserId  BIGINT         NULL,
    userTypeCode   VARCHAR(32)    NULL,
    deviceId       BIGINT         NULL,
    endpointId     VARCHAR(16)    NULL,
    httpMethod     VARCHAR(10)    NULL,
    path           NVARCHAR(500)  NULL,
    queryString    NVARCHAR(1000) NULL,
    statusCode     INT            NULL,
    durationMs     INT            NULL,
    clientIp       VARCHAR(64)    NULL,
    userAgent      NVARCHAR(300)  NULL,
    logLevel       VARCHAR(10)    NULL,
    requestBody    NVARCHAR(MAX)  NULL,
    responseBody   NVARCHAR(MAX)  NULL,
    errorCode      VARCHAR(48)    NULL,
    errorMessage   NVARCHAR(1000) NULL,
    stackTrace     NVARCHAR(4000) NULL,
    createdAt      DATETIME2(3)   NOT NULL
);
GO

CREATE TYPE sny.OUTBOUND_LOG_TVP AS TABLE (
    traceId             VARCHAR(64)    NULL,
    outboundSystemCode  VARCHAR(32)    NOT NULL,
    operation           VARCHAR(64)    NOT NULL,
    httpMethod          VARCHAR(10)    NULL,
    url                 NVARCHAR(1000) NULL,
    requestHeaders      NVARCHAR(2000) NULL,
    statusCode          INT            NULL,
    outcome             VARCHAR(16)    NOT NULL,
    durationMs          INT            NULL,
    requestBody         NVARCHAR(MAX)  NULL,
    responseBody        NVARCHAR(MAX)  NULL,
    errorMessage        NVARCHAR(1000) NULL,
    createdAt           DATETIME2(3)   NOT NULL
);
GO
