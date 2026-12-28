-- V1103: the two lookup tables of the identity tables. Java enums UserType and
-- SessionRevokeReason mirror these codes.

CREATE TABLE sny.userType (
    code         VARCHAR(32)   NOT NULL CONSTRAINT PK_userType PRIMARY KEY,
    name         NVARCHAR(100) NOT NULL,
    description  NVARCHAR(500) NULL,
    sortOrder    INT           NOT NULL CONSTRAINT DF_userType_sortOrder DEFAULT 0,
    isActive     BIT           NOT NULL CONSTRAINT DF_userType_isActive DEFAULT 1,
    createdAt    DATETIME2(3)  NOT NULL CONSTRAINT DF_userType_createdAt DEFAULT SYSUTCDATETIME()
);
INSERT INTO sny.userType (code, name, description, sortOrder) VALUES
    ('SYSTEM', N'System user', N'The machine login of a client system; calls /client/**', 1),
    ('DEVICE', N'Device user', N'The login of one cashier phone; calls /device/**', 2),
    ('ADMIN', N'Admin user', N'A portal user; calls /admin/**', 3);

CREATE TABLE sny.sessionRevokeReason (
    code         VARCHAR(32)   NOT NULL CONSTRAINT PK_sessionRevokeReason PRIMARY KEY,
    name         NVARCHAR(100) NOT NULL,
    description  NVARCHAR(500) NULL,
    sortOrder    INT           NOT NULL CONSTRAINT DF_sessionRevokeReason_sortOrder DEFAULT 0,
    isActive     BIT           NOT NULL CONSTRAINT DF_sessionRevokeReason_isActive DEFAULT 1,
    createdAt    DATETIME2(3)  NOT NULL CONSTRAINT DF_sessionRevokeReason_createdAt DEFAULT SYSUTCDATETIME()
);
-- REPLACED is the reason of the older session when the phone signs in again.
INSERT INTO sny.sessionRevokeReason (code, name, sortOrder) VALUES
    ('LOGOUT', N'Signed out', 1),
    ('ROTATION_REUSE', N'Refresh token used twice', 2),
    ('EXPIRED', N'Past its absolute end', 3),
    ('ADMIN_REVOKED', N'Ended by an operator', 4),
    ('PASSWORD_RESET', N'Password reset', 5),
    ('UNBOUND', N'Phone unbound', 6),
    ('DEACTIVATED', N'Account deactivated', 7),
    ('REPLACED', N'The phone signed in again', 8);
