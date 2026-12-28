-- ============================================================================================================
-- R: gateway procedures of module "auth": logins, sign-in counters, the phone binding,
-- device and portal sessions, the own password change, the first admin user and the session purge.
-- Called by repo/auth/*Repo.
-- Conventions as R__sny_procedures_system.sql.
-- Security counters (failed sign-ins) and the binding are single conditional UPDATEs, so parallel requests never lose
-- a count and two phones never bind one login; the service calls the counters in their own transaction
-- before it answers with the error.
-- A caller's transaction is @@TRANCOUNT > 0 or the JDBC driver's IMPLICIT_TRANSACTIONS mode (a Spring transaction,
-- where @@TRANCOUNT is 0 at its first statement): an error inside one is thrown
-- again, and a procedure never rolls a caller's transaction back (its early answers come before any write).
-- sny.userSession has filtered indexes, so every procedure that writes it must be created with QUOTED_IDENTIFIER ON.
-- Flyway does that (the JDBC default); anyone who runs this file by hand must use sqlcmd -I.
-- ============================================================================================================

-- One login by username (stored lower-case), with its client and, for a DEVICE user, its phone; empty when unknown.
-- The only procedure that returns a password hash.
CREATE OR ALTER PROCEDURE sny.GET_USER_BY_USERNAME
    @P_USERNAME        VARCHAR(64),
    @O_STATUS_CODE     NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE  NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        SELECT u.id, u.userTypeCode, u.username, u.fullName, u.passwordHash, u.isActive, u.failedLoginCount,
               u.lockedUntil, u.sessionVersion, u.mustChangePassword,
               u.clientId, c.code AS clientCode, c.isActive AS isClientActive,
               d.id AS deviceId, d.deviceCode, d.isActive AS isDeviceActive
        FROM sny.gatewayUser u
        LEFT JOIN sny.client c ON c.id = u.clientId
        LEFT JOIN sny.device d ON d.gatewayUserId = u.id
        WHERE u.username = LOWER(CAST(@P_USERNAME AS VARCHAR(64)));

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- The live state of one signed-in caller, for the access cache of the filter: the login, its client, its
-- phone and, when @P_SESSION_ID is given, that device session (only if it belongs to this login). Empty when the
-- login does not exist.
CREATE OR ALTER PROCEDURE sny.GET_USER_ACCESS
    @P_GATEWAY_USER_ID  BIGINT,
    @P_SESSION_ID       BIGINT,
    @O_STATUS_CODE      NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE   NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        SELECT u.id, u.userTypeCode, u.username, u.fullName, u.isActive, u.sessionVersion, u.mustChangePassword,
               u.clientId, c.code AS clientCode, c.isActive AS isClientActive,
               d.id AS deviceId, d.deviceCode, d.isActive AS isDeviceActive, d.installId,
               s.id AS sessionId, s.revokedAt AS sessionRevokedAt,
               s.absoluteExpiresAt AS sessionAbsoluteExpiresAt
        FROM sny.gatewayUser u
        LEFT JOIN sny.client c ON c.id = u.clientId
        LEFT JOIN sny.device d ON d.gatewayUserId = u.id
        LEFT JOIN sny.userSession s ON s.id = @P_SESSION_ID AND s.gatewayUserId = u.id
        WHERE u.id = @P_GATEWAY_USER_ID;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- One failed sign-in (a wrong password). The failure that reaches @P_MAX_FAILURES locks the login for
-- @P_LOCK_MINUTES and starts the count again at 0.
CREATE OR ALTER PROCEDURE sny.RECORD_LOGIN_FAILURE
    @P_GATEWAY_USER_ID     BIGINT,
    @P_MAX_FAILURES        INT,
    @P_LOCK_MINUTES        INT,
    @O_FAILED_LOGIN_COUNT  INT           = NULL OUTPUT,
    @O_LOCKED_UNTIL        DATETIME2(3)  = NULL OUTPUT,
    @O_STATUS_CODE         NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE      NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        DECLARE @result TABLE (failedLoginCount INT, lockedUntil DATETIME2(3));

        UPDATE sny.gatewayUser
        SET failedLoginCount = CASE WHEN failedLoginCount + 1 >= @P_MAX_FAILURES THEN 0 ELSE failedLoginCount + 1 END,
            lockedUntil = CASE WHEN failedLoginCount + 1 >= @P_MAX_FAILURES
                               THEN DATEADD(MINUTE, @P_LOCK_MINUTES, SYSUTCDATETIME())
                               ELSE lockedUntil END,
            updatedAt = SYSUTCDATETIME()
        OUTPUT inserted.failedLoginCount, inserted.lockedUntil INTO @result
        WHERE id = @P_GATEWAY_USER_ID;

        IF NOT EXISTS (SELECT 1 FROM @result)
        BEGIN
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('User ', @P_GATEWAY_USER_ID, ' does not exist');
            RETURN;
        END;

        SELECT @O_FAILED_LOGIN_COUNT = failedLoginCount, @O_LOCKED_UNTIL = lockedUntil FROM @result;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- A completed sign-in: the failure count and any lock are cleared.
CREATE OR ALTER PROCEDURE sny.RECORD_LOGIN_SUCCESS
    @P_GATEWAY_USER_ID  BIGINT,
    @P_CLIENT_IP        VARCHAR(65),
    @O_STATUS_CODE      NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE   NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        UPDATE sny.gatewayUser
        SET failedLoginCount = 0,
            lockedUntil = NULL,
            lastLoginAt = SYSUTCDATETIME(),
            lastLoginIp = @P_CLIENT_IP,
            updatedAt = SYSUTCDATETIME()
        WHERE id = @P_GATEWAY_USER_ID;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- Binds a phone to its login or checks that it is the bound phone, in one conditional UPDATE: of two
-- phones racing for an unbound login exactly one gets the row. @O_IS_NEWLY_BOUND = 1 when this call bound it.
-- '409' when the login is bound to another install; '404' when the device does not exist. The comparison is exact
-- (the column has a binary collation).
CREATE OR ALTER PROCEDURE sny.BIND_OR_VERIFY_DEVICE
    @P_DEVICE_ID        BIGINT,
    @P_INSTALL_ID       VARCHAR(65),
    @P_UPDATED_BY       NVARCHAR(129),
    @O_IS_NEWLY_BOUND   BIT           = NULL OUTPUT,
    @O_STATUS_CODE      NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE   NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    BEGIN TRY
        SET @O_IS_NEWLY_BOUND = 0;

        UPDATE sny.device
        SET installId = @P_INSTALL_ID,
            boundAt = SYSUTCDATETIME(),
            updatedAt = SYSUTCDATETIME(),
            updatedBy = @P_UPDATED_BY,
            rowVersion = rowVersion + 1
        WHERE id = @P_DEVICE_ID
          AND installId IS NULL;

        IF @@ROWCOUNT = 1
        BEGIN
            SET @O_IS_NEWLY_BOUND = 1;
            SET @O_STATUS_CODE = '200';
            SET @O_STATUS_MESSAGE = 'OK';
            RETURN;
        END;

        DECLARE @boundInstallId VARCHAR(64);
        DECLARE @deviceExists BIT = 0;
        SELECT @boundInstallId = installId, @deviceExists = 1 FROM sny.device WHERE id = @P_DEVICE_ID;

        IF @deviceExists = 0
        BEGIN
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Device ', @P_DEVICE_ID, ' does not exist');
            RETURN;
        END;
        IF @boundInstallId = @P_INSTALL_ID COLLATE Latin1_General_BIN2
        BEGIN
            SET @O_STATUS_CODE = '200';
            SET @O_STATUS_MESSAGE = 'OK';
            RETURN;
        END;

        SET @O_STATUS_CODE = '409';
        SET @O_STATUS_MESSAGE = 'This login is bound to another phone';
    END TRY
    BEGIN CATCH
        IF @callerTransaction = 1
            THROW;
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- A new session for a phone: ends the phone's live session, if any (REPLACED), and stores the new one.
-- The device row is locked first, so two sign-ins of one phone take turns and exactly one session stays live.
-- @O_REVOKED_SESSION_ID is the session that was ended, or NULL.
CREATE OR ALTER PROCEDURE sny.REPLACE_DEVICE_SESSION
    @P_GATEWAY_USER_ID      BIGINT,
    @P_DEVICE_ID            BIGINT,
    @P_REFRESH_TOKEN_HASH   CHAR(64),
    @P_SESSION_VERSION      INT,
    @P_ABSOLUTE_EXPIRES_AT  DATETIME2(3),
    @P_CLIENT_IP            VARCHAR(65),
    @P_APP_VERSION          VARCHAR(33),
    @O_SESSION_ID           BIGINT        = NULL OUTPUT,
    @O_REVOKED_SESSION_ID   BIGINT        = NULL OUTPUT,
    @O_STATUS_CODE          NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE       NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    DECLARE @ownTransaction BIT = 0;
    BEGIN TRY
        IF @@TRANCOUNT = 0
        BEGIN
            BEGIN TRANSACTION;
            SET @ownTransaction = 1;
        END;

        DECLARE @lockedDeviceId BIGINT;
        SELECT @lockedDeviceId = id
        FROM sny.device WITH (UPDLOCK, ROWLOCK)
        WHERE id = @P_DEVICE_ID AND gatewayUserId = @P_GATEWAY_USER_ID;

        IF @lockedDeviceId IS NULL
        BEGIN
            IF @ownTransaction = 1
                COMMIT TRANSACTION;
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Device ', @P_DEVICE_ID, ' of user ', @P_GATEWAY_USER_ID, ' does not exist');
            RETURN;
        END;

        DECLARE @revoked TABLE (id BIGINT);
        UPDATE sny.userSession
        SET revokedAt = SYSUTCDATETIME(),
            sessionRevokeReasonCode = 'REPLACED'
        OUTPUT inserted.id INTO @revoked
        WHERE deviceId = @P_DEVICE_ID
          AND revokedAt IS NULL;
        SELECT @O_REVOKED_SESSION_ID = MAX(id) FROM @revoked;

        INSERT INTO sny.userSession (gatewayUserId, deviceId, refreshTokenHash, sessionVersion, absoluteExpiresAt,
                                     clientIp, appVersion)
        VALUES (@P_GATEWAY_USER_ID, @P_DEVICE_ID, @P_REFRESH_TOKEN_HASH, @P_SESSION_VERSION, @P_ABSOLUTE_EXPIRES_AT,
                @P_CLIENT_IP, @P_APP_VERSION);
        SET @O_SESSION_ID = SCOPE_IDENTITY();

        IF @ownTransaction = 1
            COMMIT TRANSACTION;
        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        IF @callerTransaction = 1
            THROW;
        IF @ownTransaction = 1 AND @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        SET @O_SESSION_ID = NULL;
        SET @O_REVOKED_SESSION_ID = NULL;
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- The session whose current or previous refresh token has this hash; empty when no session has it.
-- isPreviousToken = 1 when it was found by the token that was rotated away (presenting it again is reuse).
CREATE OR ALTER PROCEDURE sny.GET_SESSION_BY_TOKEN
    @P_REFRESH_TOKEN_HASH  CHAR(64),
    @O_STATUS_CODE         NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE      NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        SELECT s.id, s.sessionKindCode, s.gatewayUserId, s.deviceId, s.sessionVersion, s.createdAt, s.lastUsedAt, s.absoluteExpiresAt,
               s.revokedAt, s.sessionRevokeReasonCode,
               CAST(CASE WHEN s.refreshTokenHash = @P_REFRESH_TOKEN_HASH THEN 0 ELSE 1 END AS BIT) AS isPreviousToken
        FROM sny.userSession s
        WHERE s.refreshTokenHash = @P_REFRESH_TOKEN_HASH
           OR s.previousRefreshTokenHash = @P_REFRESH_TOKEN_HASH;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- Replaces the refresh token of a live session in place (rotation). @O_ROWS = 0 when another request rotated it
-- first or the session ended; the caller treats that as reuse.
CREATE OR ALTER PROCEDURE sny.ROTATE_SESSION
    @P_SESSION_ID          BIGINT,
    @P_OLD_TOKEN_HASH      CHAR(64),
    @P_NEW_TOKEN_HASH      CHAR(64),
    @O_ROWS                INT           = NULL OUTPUT,
    @O_STATUS_CODE         NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE      NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        UPDATE sny.userSession
        SET previousRefreshTokenHash = refreshTokenHash,
            refreshTokenHash = @P_NEW_TOKEN_HASH,
            lastUsedAt = SYSUTCDATETIME()
        WHERE id = @P_SESSION_ID
          AND refreshTokenHash = @P_OLD_TOKEN_HASH
          AND revokedAt IS NULL;
        SET @O_ROWS = @@ROWCOUNT;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- Ends one live session with a reason of sny.sessionRevokeReason. @O_ROWS = 0 when it was unknown or already ended.
CREATE OR ALTER PROCEDURE sny.REVOKE_SESSION
    @P_SESSION_ID      BIGINT,
    @P_REASON_CODE     VARCHAR(33),
    @O_ROWS            INT           = NULL OUTPUT,
    @O_STATUS_CODE     NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE  NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    BEGIN TRY
        UPDATE sny.userSession
        SET revokedAt = SYSUTCDATETIME(),
            sessionRevokeReasonCode = @P_REASON_CODE
        WHERE id = @P_SESSION_ID
          AND revokedAt IS NULL;
        SET @O_ROWS = @@ROWCOUNT;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        IF @callerTransaction = 1
            THROW;
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-AUTH.05: a new portal session of an ADMIN user. A user may hold several (several browsers).
-- '404' when the user does not exist or is not an ADMIN user.
CREATE OR ALTER PROCEDURE sny.INSERT_PORTAL_SESSION
    @P_GATEWAY_USER_ID      BIGINT,
    @P_REFRESH_TOKEN_HASH   CHAR(64),
    @P_SESSION_VERSION      INT,
    @P_ABSOLUTE_EXPIRES_AT  DATETIME2(3),
    @P_CLIENT_IP            VARCHAR(65),
    @O_SESSION_ID           BIGINT        = NULL OUTPUT,
    @O_STATUS_CODE          NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE       NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF NOT EXISTS (SELECT 1 FROM sny.gatewayUser WHERE id = @P_GATEWAY_USER_ID AND userTypeCode = 'ADMIN')
        BEGIN
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Admin user ', @P_GATEWAY_USER_ID, ' does not exist');
            RETURN;
        END;

        INSERT INTO sny.userSession (sessionKindCode, gatewayUserId, deviceId, refreshTokenHash, sessionVersion,
                                     absoluteExpiresAt, clientIp)
        VALUES ('PORTAL', @P_GATEWAY_USER_ID, NULL, @P_REFRESH_TOKEN_HASH, @P_SESSION_VERSION, @P_ABSOLUTE_EXPIRES_AT,
                @P_CLIENT_IP);
        SET @O_SESSION_ID = SCOPE_IDENTITY();

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        IF @callerTransaction = 1
            THROW;
        SET @O_SESSION_ID = NULL;
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-AUTH.08: an ADMIN user's own new password (hashed in Java). Clears mustChangePassword, bumps the session version
-- (every older access token stops), ends the calling browser's session @P_CURRENT_SESSION_ID (REPLACED; NULL when the
-- browser sent no usable cookie) and every other live session of the user (PASSWORD_CHANGED), and starts one new
-- portal session with the new session version. '404' when the user does not exist or is not an ADMIN user.
CREATE OR ALTER PROCEDURE sny.CHANGE_OWN_PASSWORD
    @P_GATEWAY_USER_ID      BIGINT,
    @P_PASSWORD_HASH        VARCHAR(101),
    @P_CURRENT_SESSION_ID   BIGINT,
    @P_REFRESH_TOKEN_HASH   CHAR(64),
    @P_ABSOLUTE_EXPIRES_AT  DATETIME2(3),
    @P_CLIENT_IP            VARCHAR(65),
    @P_UPDATED_BY           NVARCHAR(129),
    @O_SESSION_ID           BIGINT        = NULL OUTPUT,
    @O_SESSION_VERSION      INT           = NULL OUTPUT,
    @O_STATUS_CODE          NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE       NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    DECLARE @ownTransaction BIT = 0;
    BEGIN TRY
        IF @@TRANCOUNT = 0
        BEGIN
            BEGIN TRANSACTION;
            SET @ownTransaction = 1;
        END;

        DECLARE @changed TABLE (sessionVersion INT);
        UPDATE sny.gatewayUser
        SET passwordHash = @P_PASSWORD_HASH,
            passwordChangedAt = SYSUTCDATETIME(),
            mustChangePassword = 0,
            sessionVersion = sessionVersion + 1,
            updatedAt = SYSUTCDATETIME(),
            updatedBy = @P_UPDATED_BY,
            rowVersion = rowVersion + 1
        OUTPUT inserted.sessionVersion INTO @changed
        WHERE id = @P_GATEWAY_USER_ID
          AND userTypeCode = 'ADMIN';

        SELECT @O_SESSION_VERSION = sessionVersion FROM @changed;
        IF @O_SESSION_VERSION IS NULL
        BEGIN
            IF @ownTransaction = 1
                COMMIT TRANSACTION;
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Admin user ', @P_GATEWAY_USER_ID, ' does not exist');
            RETURN;
        END;

        UPDATE sny.userSession
        SET revokedAt = SYSUTCDATETIME(),
            sessionRevokeReasonCode = CASE WHEN id = @P_CURRENT_SESSION_ID THEN 'REPLACED' ELSE 'PASSWORD_CHANGED' END
        WHERE gatewayUserId = @P_GATEWAY_USER_ID
          AND revokedAt IS NULL;

        INSERT INTO sny.userSession (sessionKindCode, gatewayUserId, deviceId, refreshTokenHash, sessionVersion,
                                     absoluteExpiresAt, clientIp)
        VALUES ('PORTAL', @P_GATEWAY_USER_ID, NULL, @P_REFRESH_TOKEN_HASH, @O_SESSION_VERSION, @P_ABSOLUTE_EXPIRES_AT,
                @P_CLIENT_IP);
        SET @O_SESSION_ID = SCOPE_IDENTITY();

        IF @ownTransaction = 1
            COMMIT TRANSACTION;
        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        IF @callerTransaction = 1
            THROW;
        IF @ownTransaction = 1 AND @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        SET @O_SESSION_ID = NULL;
        SET @O_SESSION_VERSION = NULL;
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- The first admin user, called by the bootstrap command with a BCrypt hash made in Java.
-- '409' while an active ADMIN user exists, or when the username is taken.
CREATE OR ALTER PROCEDURE sny.BOOTSTRAP_ADMIN_USER
    @P_USERNAME         VARCHAR(65),
    @P_FULL_NAME        NVARCHAR(129),
    @P_PASSWORD_HASH    VARCHAR(101),
    @P_CREATED_BY       NVARCHAR(129),
    @O_GATEWAY_USER_ID  BIGINT        = NULL OUTPUT,
    @O_STATUS_CODE      NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE   NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    DECLARE @ownTransaction BIT = 0;
    BEGIN TRY
        IF @@TRANCOUNT = 0
        BEGIN
            BEGIN TRANSACTION;
            SET @ownTransaction = 1;
        END;

        -- the range lock makes two parallel bootstraps take turns, so at most one admin user is created
        IF EXISTS (SELECT 1
                   FROM sny.gatewayUser WITH (UPDLOCK, HOLDLOCK)
                   WHERE userTypeCode = 'ADMIN' AND isActive = 1)
        BEGIN
            IF @ownTransaction = 1
                COMMIT TRANSACTION;
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'An admin user already exists';
            RETURN;
        END;
        IF EXISTS (SELECT 1 FROM sny.gatewayUser WHERE username = LOWER(@P_USERNAME))
        BEGIN
            IF @ownTransaction = 1
                COMMIT TRANSACTION;
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'A user with this username already exists';
            RETURN;
        END;

        -- the printed password was seen on a console: it must be changed at the first portal sign-in
        INSERT INTO sny.gatewayUser (userTypeCode, clientId, username, fullName, passwordHash, mustChangePassword,
                                     createdBy, updatedBy)
        VALUES ('ADMIN', NULL, LOWER(@P_USERNAME), @P_FULL_NAME, @P_PASSWORD_HASH, 1, @P_CREATED_BY, @P_CREATED_BY);
        SET @O_GATEWAY_USER_ID = SCOPE_IDENTITY();

        IF @ownTransaction = 1
            COMMIT TRANSACTION;
        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        IF @callerTransaction = 1
            THROW;
        IF @ownTransaction = 1 AND @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        SET @O_GATEWAY_USER_ID = NULL;
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- SessionPurgeJob: deletes device and portal sessions that were revoked, or passed their absolute end, before
-- @P_OLDER_THAN.
CREATE OR ALTER PROCEDURE sny.PURGE_SESSIONS
    @P_OLDER_THAN      DATETIME2(3),
    @O_ROWS            INT           = NULL OUTPUT,
    @O_STATUS_CODE     NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE  NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        DELETE FROM sny.userSession
        WHERE revokedAt < @P_OLDER_THAN
           OR (revokedAt IS NULL AND absoluteExpiresAt < @P_OLDER_THAN);
        SET @O_ROWS = @@ROWCOUNT;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- ============================================================================================================
-- User management (U-ADM.08–13). The admin writes follow R__sny_procedures_client.sql: the
-- service reads the user before and after with GET_USER inside the write transaction; the write procedure checks
-- @P_ROW_VERSION under an update lock and sets @O_REASON on a refusal ('STALE', 'DUPLICATE_USERNAME',
-- 'CLIENT_NOT_FOUND', 'LAST_ADMIN'). Every action that must end a user's tokens bumps sessionVersion and ends the
-- user's device sessions in the same transaction.
-- ============================================================================================================

-- U-ADM.08: one page of logins. Filters are optional; @P_SEARCH is a username prefix; @P_SORT is one of
-- 'username,ASC', 'username,DESC', 'lastLoginAt,ASC', 'lastLoginAt,DESC'. RS1 the page, RS2 the total.
CREATE OR ALTER PROCEDURE sny.GET_USERS
    @P_CLIENT_ID        BIGINT,
    @P_USER_TYPE_CODE   VARCHAR(32),
    @P_IS_ACTIVE        BIT,
    @P_SEARCH           VARCHAR(64),
    @P_SORT             VARCHAR(32),
    @P_OFFSET           INT,
    @P_SIZE             INT,
    @O_STATUS_CODE      NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE   NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        SELECT u.id, u.userTypeCode, u.clientId, c.code AS clientCode, u.username, u.fullName, u.isActive,
               CAST(CASE WHEN u.lockedUntil > SYSUTCDATETIME() THEN 1 ELSE 0 END AS BIT) AS isLocked,
               CASE WHEN u.lockedUntil > SYSUTCDATETIME() THEN u.lockedUntil END AS lockedUntil,
               u.lastLoginAt, u.mustChangePassword, d.id AS deviceId, d.deviceCode, u.createdAt, u.updatedAt,
               u.updatedBy, u.rowVersion
        FROM sny.gatewayUser u
        LEFT JOIN sny.client c ON c.id = u.clientId
        LEFT JOIN sny.device d ON d.gatewayUserId = u.id
        WHERE (@P_CLIENT_ID IS NULL OR u.clientId = @P_CLIENT_ID)
          AND (@P_USER_TYPE_CODE IS NULL OR u.userTypeCode = CAST(@P_USER_TYPE_CODE AS VARCHAR(32)))
          AND (@P_IS_ACTIVE IS NULL OR u.isActive = @P_IS_ACTIVE)
          AND (@P_SEARCH IS NULL OR LEFT(u.username, LEN(@P_SEARCH)) = CAST(@P_SEARCH AS VARCHAR(64)))
        ORDER BY
            CASE WHEN @P_SORT = 'username,DESC' THEN u.username END DESC,
            CASE WHEN @P_SORT = 'lastLoginAt,ASC' THEN u.lastLoginAt END ASC,
            CASE WHEN @P_SORT = 'lastLoginAt,DESC' THEN u.lastLoginAt END DESC,
            u.username ASC,
            u.id ASC
        OFFSET @P_OFFSET ROWS FETCH NEXT @P_SIZE ROWS ONLY
        OPTION (RECOMPILE);

        SELECT COUNT_BIG(*) AS totalItems
        FROM sny.gatewayUser u
        WHERE (@P_CLIENT_ID IS NULL OR u.clientId = @P_CLIENT_ID)
          AND (@P_USER_TYPE_CODE IS NULL OR u.userTypeCode = CAST(@P_USER_TYPE_CODE AS VARCHAR(32)))
          AND (@P_IS_ACTIVE IS NULL OR u.isActive = @P_IS_ACTIVE)
          AND (@P_SEARCH IS NULL OR LEFT(u.username, LEN(@P_SEARCH)) = CAST(@P_SEARCH AS VARCHAR(64)))
        OPTION (RECOMPILE);

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- One login as the admin sees it (no password hash); empty when it does not exist.
CREATE OR ALTER PROCEDURE sny.GET_USER
    @P_GATEWAY_USER_ID  BIGINT,
    @O_STATUS_CODE      NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE   NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        SELECT u.id, u.userTypeCode, u.clientId, c.code AS clientCode, u.username, u.fullName, u.isActive,
               CAST(CASE WHEN u.lockedUntil > SYSUTCDATETIME() THEN 1 ELSE 0 END AS BIT) AS isLocked,
               CASE WHEN u.lockedUntil > SYSUTCDATETIME() THEN u.lockedUntil END AS lockedUntil,
               u.lastLoginAt, u.mustChangePassword, d.id AS deviceId, d.deviceCode, u.createdAt, u.updatedAt,
               u.updatedBy, u.rowVersion
        FROM sny.gatewayUser u
        LEFT JOIN sny.client c ON c.id = u.clientId
        LEFT JOIN sny.device d ON d.gatewayUserId = u.id
        WHERE u.id = @P_GATEWAY_USER_ID;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-ADM.09: a SYSTEM or ADMIN login with a password generated and hashed in Java. A phone's DEVICE login
-- is made by INSERT_DEVICE (R__sny_procedures_device.sql).
CREATE OR ALTER PROCEDURE sny.INSERT_USER
    @P_USER_TYPE_CODE    VARCHAR(33),
    @P_CLIENT_ID         BIGINT,
    @P_USERNAME          VARCHAR(65),
    @P_FULL_NAME         NVARCHAR(129),
    @P_PASSWORD_HASH     VARCHAR(101),
    @P_CREATED_BY        NVARCHAR(129),
    @O_GATEWAY_USER_ID   BIGINT        = NULL OUTPUT,
    @O_REASON            VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE       NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE    NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF @P_CLIENT_ID IS NOT NULL AND NOT EXISTS (SELECT 1 FROM sny.client WHERE id = @P_CLIENT_ID)
        BEGIN
            SET @O_REASON = 'CLIENT_NOT_FOUND';
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Client ', @P_CLIENT_ID, ' does not exist');
            RETURN;
        END;
        IF EXISTS (SELECT 1 FROM sny.gatewayUser WHERE username = LOWER(@P_USERNAME))
        BEGIN
            SET @O_REASON = 'DUPLICATE_USERNAME';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'This username is already taken';
            RETURN;
        END;

        -- a generated ADMIN password must be changed at the next sign-in; SYSTEM passwords stay generated
        INSERT INTO sny.gatewayUser (userTypeCode, clientId, username, fullName, passwordHash, mustChangePassword,
                                     createdBy, updatedBy)
        VALUES (@P_USER_TYPE_CODE, @P_CLIENT_ID, LOWER(@P_USERNAME), @P_FULL_NAME, @P_PASSWORD_HASH,
                CASE WHEN @P_USER_TYPE_CODE = 'ADMIN' THEN 1 ELSE 0 END, @P_CREATED_BY, @P_CREATED_BY);
        SET @O_GATEWAY_USER_ID = SCOPE_IDENTITY();

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        IF @callerTransaction = 1
            THROW;
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-ADM.10: full name and switch of a login. Switching off the last active ADMIN login is refused ('LAST_ADMIN');
-- switching a login off bumps its session version and ends its device sessions (DEACTIVATED).
CREATE OR ALTER PROCEDURE sny.UPDATE_USER
    @P_GATEWAY_USER_ID       BIGINT,
    @P_FULL_NAME             NVARCHAR(129),
    @P_IS_ACTIVE             BIT,
    @P_ROW_VERSION           INT,
    @P_UPDATED_BY            NVARCHAR(129),
    @O_CURRENT_ROW_VERSION   INT           = NULL OUTPUT,
    @O_REASON                VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE           NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE        NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    DECLARE @ownTransaction BIT = 0;
    BEGIN TRY
        IF @@TRANCOUNT = 0
        BEGIN
            BEGIN TRANSACTION;
            SET @ownTransaction = 1;
        END;

        DECLARE @wasActive BIT;
        DECLARE @userTypeCode VARCHAR(32);
        SELECT @O_CURRENT_ROW_VERSION = rowVersion, @wasActive = isActive, @userTypeCode = userTypeCode
        FROM sny.gatewayUser WITH (UPDLOCK, ROWLOCK)
        WHERE id = @P_GATEWAY_USER_ID;

        IF @O_CURRENT_ROW_VERSION IS NULL
        BEGIN
            IF @ownTransaction = 1
                COMMIT TRANSACTION;
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('User ', @P_GATEWAY_USER_ID, ' does not exist');
            RETURN;
        END;
        IF @O_CURRENT_ROW_VERSION <> @P_ROW_VERSION
        BEGIN
            IF @ownTransaction = 1
                COMMIT TRANSACTION;
            SET @O_REASON = 'STALE';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'Changed by someone else';
            RETURN;
        END;
        -- the range lock makes two operators switching off the last two admins take turns
        IF @userTypeCode = 'ADMIN' AND @wasActive = 1 AND @P_IS_ACTIVE = 0
           AND NOT EXISTS (SELECT 1
                           FROM sny.gatewayUser WITH (UPDLOCK, HOLDLOCK)
                           WHERE userTypeCode = 'ADMIN' AND isActive = 1 AND id <> @P_GATEWAY_USER_ID)
        BEGIN
            IF @ownTransaction = 1
                COMMIT TRANSACTION;
            SET @O_REASON = 'LAST_ADMIN';
            SET @O_STATUS_CODE = '422';
            SET @O_STATUS_MESSAGE = 'The last active admin user cannot be disabled';
            RETURN;
        END;

        UPDATE sny.gatewayUser
        SET fullName = @P_FULL_NAME,
            isActive = @P_IS_ACTIVE,
            sessionVersion = CASE WHEN @wasActive = 1 AND @P_IS_ACTIVE = 0 THEN sessionVersion + 1
                                  ELSE sessionVersion END,
            updatedAt = SYSUTCDATETIME(),
            updatedBy = @P_UPDATED_BY,
            rowVersion = rowVersion + 1
        WHERE id = @P_GATEWAY_USER_ID;
        SET @O_CURRENT_ROW_VERSION = @O_CURRENT_ROW_VERSION + 1;

        IF @wasActive = 1 AND @P_IS_ACTIVE = 0
            UPDATE sny.userSession
            SET revokedAt = SYSUTCDATETIME(),
                sessionRevokeReasonCode = 'DEACTIVATED'
            WHERE gatewayUserId = @P_GATEWAY_USER_ID
              AND revokedAt IS NULL;

        IF @ownTransaction = 1
            COMMIT TRANSACTION;
        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        IF @callerTransaction = 1
            THROW;
        IF @ownTransaction = 1 AND @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-ADM.11: a new generated password (hashed in Java); clears the lock, bumps the session version and ends the
-- user's device and portal sessions (PASSWORD_RESET). An ADMIN user must change it at the next sign-in.
CREATE OR ALTER PROCEDURE sny.RESET_USER_PASSWORD
    @P_GATEWAY_USER_ID       BIGINT,
    @P_PASSWORD_HASH         VARCHAR(101),
    @P_ROW_VERSION           INT,
    @P_UPDATED_BY            NVARCHAR(129),
    @O_CURRENT_ROW_VERSION   INT           = NULL OUTPUT,
    @O_REASON                VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE           NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE        NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    DECLARE @ownTransaction BIT = 0;
    BEGIN TRY
        IF @@TRANCOUNT = 0
        BEGIN
            BEGIN TRANSACTION;
            SET @ownTransaction = 1;
        END;

        UPDATE sny.gatewayUser
        SET passwordHash = @P_PASSWORD_HASH,
            passwordChangedAt = SYSUTCDATETIME(),
            mustChangePassword = CASE WHEN userTypeCode = 'ADMIN' THEN 1 ELSE 0 END,
            failedLoginCount = 0,
            lockedUntil = NULL,
            sessionVersion = sessionVersion + 1,
            updatedAt = SYSUTCDATETIME(),
            updatedBy = @P_UPDATED_BY,
            rowVersion = rowVersion + 1
        WHERE id = @P_GATEWAY_USER_ID
          AND rowVersion = @P_ROW_VERSION;

        IF @@ROWCOUNT = 0
        BEGIN
            IF @ownTransaction = 1
                COMMIT TRANSACTION;
            SELECT @O_CURRENT_ROW_VERSION = rowVersion FROM sny.gatewayUser WHERE id = @P_GATEWAY_USER_ID;
            IF @O_CURRENT_ROW_VERSION IS NULL
            BEGIN
                SET @O_STATUS_CODE = '404';
                SET @O_STATUS_MESSAGE = CONCAT('User ', @P_GATEWAY_USER_ID, ' does not exist');
                RETURN;
            END;
            SET @O_REASON = 'STALE';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'Changed by someone else';
            RETURN;
        END;
        SET @O_CURRENT_ROW_VERSION = @P_ROW_VERSION + 1;

        UPDATE sny.userSession
        SET revokedAt = SYSUTCDATETIME(),
            sessionRevokeReasonCode = 'PASSWORD_RESET'
        WHERE gatewayUserId = @P_GATEWAY_USER_ID
          AND revokedAt IS NULL;

        IF @ownTransaction = 1
            COMMIT TRANSACTION;
        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        IF @callerTransaction = 1
            THROW;
        IF @ownTransaction = 1 AND @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-ADM.12: clears a sign-in lock and the failure count.
CREATE OR ALTER PROCEDURE sny.UNLOCK_USER
    @P_GATEWAY_USER_ID       BIGINT,
    @P_ROW_VERSION           INT,
    @P_UPDATED_BY            NVARCHAR(129),
    @O_CURRENT_ROW_VERSION   INT           = NULL OUTPUT,
    @O_REASON                VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE           NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE        NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    BEGIN TRY
        UPDATE sny.gatewayUser
        SET failedLoginCount = 0,
            lockedUntil = NULL,
            updatedAt = SYSUTCDATETIME(),
            updatedBy = @P_UPDATED_BY,
            rowVersion = rowVersion + 1
        WHERE id = @P_GATEWAY_USER_ID
          AND rowVersion = @P_ROW_VERSION;

        IF @@ROWCOUNT = 1
        BEGIN
            SET @O_CURRENT_ROW_VERSION = @P_ROW_VERSION + 1;
            SET @O_STATUS_CODE = '200';
            SET @O_STATUS_MESSAGE = 'OK';
            RETURN;
        END;

        SELECT @O_CURRENT_ROW_VERSION = rowVersion FROM sny.gatewayUser WHERE id = @P_GATEWAY_USER_ID;
        IF @O_CURRENT_ROW_VERSION IS NULL
        BEGIN
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('User ', @P_GATEWAY_USER_ID, ' does not exist');
            RETURN;
        END;
        SET @O_REASON = 'STALE';
        SET @O_STATUS_CODE = '409';
        SET @O_STATUS_MESSAGE = 'Changed by someone else';
    END TRY
    BEGIN CATCH
        IF @callerTransaction = 1
            THROW;
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-ADM.13: every token of the login stops working: the session version moves on and its device sessions end
-- (ADMIN_REVOKED).
CREATE OR ALTER PROCEDURE sny.REVOKE_USER_SESSIONS
    @P_GATEWAY_USER_ID       BIGINT,
    @P_ROW_VERSION           INT,
    @P_UPDATED_BY            NVARCHAR(129),
    @O_CURRENT_ROW_VERSION   INT           = NULL OUTPUT,
    @O_REASON                VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE           NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE        NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    DECLARE @ownTransaction BIT = 0;
    BEGIN TRY
        IF @@TRANCOUNT = 0
        BEGIN
            BEGIN TRANSACTION;
            SET @ownTransaction = 1;
        END;

        UPDATE sny.gatewayUser
        SET sessionVersion = sessionVersion + 1,
            updatedAt = SYSUTCDATETIME(),
            updatedBy = @P_UPDATED_BY,
            rowVersion = rowVersion + 1
        WHERE id = @P_GATEWAY_USER_ID
          AND rowVersion = @P_ROW_VERSION;

        IF @@ROWCOUNT = 0
        BEGIN
            IF @ownTransaction = 1
                COMMIT TRANSACTION;
            SELECT @O_CURRENT_ROW_VERSION = rowVersion FROM sny.gatewayUser WHERE id = @P_GATEWAY_USER_ID;
            IF @O_CURRENT_ROW_VERSION IS NULL
            BEGIN
                SET @O_STATUS_CODE = '404';
                SET @O_STATUS_MESSAGE = CONCAT('User ', @P_GATEWAY_USER_ID, ' does not exist');
                RETURN;
            END;
            SET @O_REASON = 'STALE';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'Changed by someone else';
            RETURN;
        END;
        SET @O_CURRENT_ROW_VERSION = @P_ROW_VERSION + 1;

        UPDATE sny.userSession
        SET revokedAt = SYSUTCDATETIME(),
            sessionRevokeReasonCode = 'ADMIN_REVOKED'
        WHERE gatewayUserId = @P_GATEWAY_USER_ID
          AND revokedAt IS NULL;

        IF @ownTransaction = 1
            COMMIT TRANSACTION;
        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        IF @callerTransaction = 1
            THROW;
        IF @ownTransaction = 1 AND @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO
