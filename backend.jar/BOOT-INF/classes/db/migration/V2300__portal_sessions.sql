-- V2300: portal sessions and must-change-password.
-- sny.userSession now holds the refresh-token sessions of portal users too: a session kind, a NULL-able device and
-- the one-live-session-per-phone index limited to device rows. A generated ADMIN password must be changed at the next
-- sign-in (gatewayUser.mustChangePassword). The lookup is seeded here because the new column references it.

CREATE TABLE sny.sessionKind (
    code         VARCHAR(32)   NOT NULL CONSTRAINT PK_sessionKind PRIMARY KEY,
    name         NVARCHAR(100) NOT NULL,
    description  NVARCHAR(500) NULL,
    sortOrder    INT           NOT NULL CONSTRAINT DF_sessionKind_sortOrder DEFAULT 0,
    isActive     BIT           NOT NULL CONSTRAINT DF_sessionKind_isActive DEFAULT 1,
    createdAt    DATETIME2(3)  NOT NULL CONSTRAINT DF_sessionKind_createdAt DEFAULT SYSUTCDATETIME()
);
INSERT INTO sny.sessionKind (code, name, description, sortOrder) VALUES
    ('DEVICE', N'Cashier phone', N'The session of one cashier phone; refresh token in the U-AUTH.02 body', 1),
    ('PORTAL', N'Portal browser', N'The session of a portal user in one browser; refresh token in a cookie', 2);
GO

-- existing rows are device sessions
ALTER TABLE sny.userSession ADD sessionKindCode VARCHAR(32) NOT NULL
    CONSTRAINT DF_userSession_sessionKindCode DEFAULT 'DEVICE'
    CONSTRAINT FK_userSession_sessionKindCode REFERENCES sny.sessionKind (code);
GO

-- a NULL device is allowed only for a portal session; SQL Server treats NULLs as equal in a unique index, so the
-- one-live-session-per-phone index must leave portal rows out
DROP INDEX UQ_userSession_deviceId_live ON sny.userSession;
ALTER TABLE sny.userSession ALTER COLUMN deviceId BIGINT NULL;
ALTER TABLE sny.userSession ADD CONSTRAINT CK_userSession_kind
    CHECK ((sessionKindCode = 'DEVICE' AND deviceId IS NOT NULL) OR (sessionKindCode = 'PORTAL' AND deviceId IS NULL));
CREATE UNIQUE INDEX UQ_userSession_deviceId_live ON sny.userSession (deviceId)
    WHERE revokedAt IS NULL AND deviceId IS NOT NULL;
GO

ALTER TABLE sny.gatewayUser ADD mustChangePassword BIT NOT NULL
    CONSTRAINT DF_gatewayUser_mustChangePassword DEFAULT 0;
GO
ALTER TABLE sny.gatewayUser ADD CONSTRAINT CK_gatewayUser_mustChangePassword
    CHECK (mustChangePassword = 0 OR userTypeCode = 'ADMIN');
GO
