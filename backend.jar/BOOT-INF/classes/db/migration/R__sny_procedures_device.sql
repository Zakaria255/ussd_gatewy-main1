-- ============================================================================================================
-- R: gateway procedures of module "device" (U-DEV.01–02, U-ADM.14–20): cashier phones as the admin manages them, and the profile and heartbeat of
-- a phone. Called by repo/device/*Repo. Conventions as R__sny_procedures_client.sql (the service reads the phone
-- before and after inside the write transaction; refusals in @O_REASON).
-- "Online" is one rule everywhere: lastSeenAt within @P_ONLINE_SECONDS (sny.device.online-seconds).
-- The PIN never leaves the database here: rows say only whether one is set (isPinSet).
-- Every action that must end a phone's sign-in (switching it off, unbinding it) bumps its login's session version
-- and ends its live session in the same transaction. sny.userSession has filtered indexes: by hand use sqlcmd -I.
-- ============================================================================================================

-- U-ADM.14: one page of phones. Filters are optional: @P_PROVIDER_ID matches the USSD provider or a pay-in
-- provider; @P_SEARCH is a device-code prefix; @P_SORT one of 'deviceCode,ASC', 'deviceCode,DESC', 'lastSeenAt,ASC',
-- 'lastSeenAt,DESC'. RS1 the page, RS2 the total, RS3 the pay-in providers of the phones of the page.
CREATE OR ALTER PROCEDURE sny.GET_DEVICES
    @P_CLIENT_ID       BIGINT,
    @P_PROVIDER_ID     BIGINT,
    @P_IS_ACTIVE       BIT,
    @P_IS_ONLINE       BIT,
    @P_SEARCH          VARCHAR(32),
    @P_ONLINE_SECONDS  INT,
    @P_SORT            VARCHAR(32),
    @P_OFFSET          INT,
    @P_SIZE            INT,
    @O_STATUS_CODE     NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE  NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        DECLARE @onlineSince DATETIME2(3) = DATEADD(SECOND, -@P_ONLINE_SECONDS, SYSUTCDATETIME());
        DECLARE @matching TABLE (id BIGINT PRIMARY KEY, deviceCode VARCHAR(32), lastSeenAt DATETIME2(3));

        INSERT INTO @matching (id, deviceCode, lastSeenAt)
        SELECT d.id, d.deviceCode, d.lastSeenAt
        FROM sny.device d
        WHERE (@P_CLIENT_ID IS NULL OR d.clientId = @P_CLIENT_ID)
          AND (@P_IS_ACTIVE IS NULL OR d.isActive = @P_IS_ACTIVE)
          AND (@P_SEARCH IS NULL OR LEFT(d.deviceCode, LEN(@P_SEARCH)) = CAST(@P_SEARCH AS VARCHAR(32)))
          AND (@P_IS_ONLINE IS NULL
               OR (@P_IS_ONLINE = 1 AND d.lastSeenAt >= @onlineSince)
               OR (@P_IS_ONLINE = 0 AND (d.lastSeenAt IS NULL OR d.lastSeenAt < @onlineSince)))
          AND (@P_PROVIDER_ID IS NULL
               OR d.ussdProviderId = @P_PROVIDER_ID
               OR EXISTS (SELECT 1 FROM sny.devicePayinProvider dp
                          WHERE dp.deviceId = d.id AND dp.providerId = @P_PROVIDER_ID))
        OPTION (RECOMPILE);

        DECLARE @page TABLE (id BIGINT PRIMARY KEY, position INT);
        WITH ordered AS (
            SELECT id, ROW_NUMBER() OVER (ORDER BY
                       CASE WHEN @P_SORT = 'deviceCode,DESC' THEN deviceCode END DESC,
                       CASE WHEN @P_SORT = 'lastSeenAt,ASC' THEN lastSeenAt END ASC,
                       CASE WHEN @P_SORT = 'lastSeenAt,DESC' THEN lastSeenAt END DESC,
                       deviceCode ASC, id ASC) AS position
            FROM @matching
        )
        INSERT INTO @page (id, position)
        SELECT id, position
        FROM ordered
        WHERE position > @P_OFFSET
          AND position <= @P_OFFSET + @P_SIZE;

        SELECT d.id, d.clientId, c.code AS clientCode, d.deviceCode, d.name, d.isActive, d.gatewayUserId, u.username,
               CAST(CASE WHEN d.installId IS NULL THEN 0 ELSE 1 END AS BIT) AS isBound, d.boundAt,
               d.ussdProviderId, up.code AS ussdProviderCode, d.ussdPhoneNumber, d.canExecutePayout,
               d.canExecuteNameCheck, CAST(CASE WHEN d.pinEncrypted IS NULL THEN 0 ELSE 1 END AS BIT) AS isPinSet,
               CAST(CASE WHEN d.lastSeenAt >= @onlineSince THEN 1 ELSE 0 END AS BIT) AS isOnline,
               d.lastSeenAt, d.appVersion, d.batteryPercent, d.isUssdReady, d.isSmsReady, d.createdAt, d.updatedAt,
               d.updatedBy, d.rowVersion
        FROM @page p
        JOIN sny.device d ON d.id = p.id
        JOIN sny.client c ON c.id = d.clientId
        JOIN sny.gatewayUser u ON u.id = d.gatewayUserId
        LEFT JOIN sny.provider up ON up.id = d.ussdProviderId
        ORDER BY p.position;

        SELECT COUNT_BIG(*) AS totalItems FROM @matching;

        SELECT dp.deviceId, dp.providerId, pr.code AS providerCode, dp.walletPhoneNumber, dp.isActive
        FROM @page p
        JOIN sny.devicePayinProvider dp ON dp.deviceId = p.id
        JOIN sny.provider pr ON pr.id = dp.providerId
        ORDER BY dp.deviceId, pr.code;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-ADM.15 and the before/after of every phone write: RS1 the phone (empty when unknown), RS2 its pay-in providers.
CREATE OR ALTER PROCEDURE sny.GET_DEVICE
    @P_DEVICE_ID       BIGINT,
    @P_ONLINE_SECONDS  INT,
    @O_STATUS_CODE     NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE  NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        DECLARE @onlineSince DATETIME2(3) = DATEADD(SECOND, -@P_ONLINE_SECONDS, SYSUTCDATETIME());

        SELECT d.id, d.clientId, c.code AS clientCode, d.deviceCode, d.name, d.isActive, d.gatewayUserId, u.username,
               CAST(CASE WHEN d.installId IS NULL THEN 0 ELSE 1 END AS BIT) AS isBound, d.boundAt,
               d.ussdProviderId, up.code AS ussdProviderCode, d.ussdPhoneNumber, d.canExecutePayout,
               d.canExecuteNameCheck, CAST(CASE WHEN d.pinEncrypted IS NULL THEN 0 ELSE 1 END AS BIT) AS isPinSet,
               CAST(CASE WHEN d.lastSeenAt >= @onlineSince THEN 1 ELSE 0 END AS BIT) AS isOnline,
               d.lastSeenAt, d.appVersion, d.batteryPercent, d.isUssdReady, d.isSmsReady, d.createdAt, d.updatedAt,
               d.updatedBy, d.rowVersion
        FROM sny.device d
        JOIN sny.client c ON c.id = d.clientId
        JOIN sny.gatewayUser u ON u.id = d.gatewayUserId
        LEFT JOIN sny.provider up ON up.id = d.ussdProviderId
        WHERE d.id = @P_DEVICE_ID;

        SELECT dp.deviceId, dp.providerId, pr.code AS providerCode, dp.walletPhoneNumber, dp.isActive
        FROM sny.devicePayinProvider dp
        JOIN sny.provider pr ON pr.id = dp.providerId
        WHERE dp.deviceId = @P_DEVICE_ID
        ORDER BY pr.code;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-ADM.16: a phone and its DEVICE login in one transaction; the password is generated and hashed in Java.
-- 'CLIENT_NOT_FOUND', 'DUPLICATE_DEVICE_CODE', 'DUPLICATE_USERNAME'.
CREATE OR ALTER PROCEDURE sny.INSERT_DEVICE
    @P_CLIENT_ID         BIGINT,
    @P_DEVICE_CODE       VARCHAR(33),
    @P_NAME              NVARCHAR(101),
    @P_USERNAME          VARCHAR(65),
    @P_PASSWORD_HASH     VARCHAR(101),
    @P_CREATED_BY        NVARCHAR(129),
    @O_DEVICE_ID         BIGINT        = NULL OUTPUT,
    @O_GATEWAY_USER_ID   BIGINT        = NULL OUTPUT,
    @O_REASON            VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE       NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE    NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    DECLARE @ownTransaction BIT = 0;
    BEGIN TRY
        IF NOT EXISTS (SELECT 1 FROM sny.client WHERE id = @P_CLIENT_ID)
        BEGIN
            SET @O_REASON = 'CLIENT_NOT_FOUND';
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Client ', @P_CLIENT_ID, ' does not exist');
            RETURN;
        END;
        IF EXISTS (SELECT 1 FROM sny.device WHERE deviceCode = @P_DEVICE_CODE)
        BEGIN
            SET @O_REASON = 'DUPLICATE_DEVICE_CODE';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'A device with this code already exists';
            RETURN;
        END;
        IF EXISTS (SELECT 1 FROM sny.gatewayUser WHERE username = LOWER(@P_USERNAME))
        BEGIN
            SET @O_REASON = 'DUPLICATE_USERNAME';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'This username is already taken';
            RETURN;
        END;

        IF @@TRANCOUNT = 0
        BEGIN
            BEGIN TRANSACTION;
            SET @ownTransaction = 1;
        END;

        INSERT INTO sny.gatewayUser (userTypeCode, clientId, username, fullName, passwordHash, createdBy, updatedBy)
        VALUES ('DEVICE', @P_CLIENT_ID, LOWER(@P_USERNAME), @P_NAME, @P_PASSWORD_HASH, @P_CREATED_BY, @P_CREATED_BY);
        SET @O_GATEWAY_USER_ID = SCOPE_IDENTITY();

        INSERT INTO sny.device (clientId, gatewayUserId, deviceCode, name, createdBy, updatedBy)
        VALUES (@P_CLIENT_ID, @O_GATEWAY_USER_ID, @P_DEVICE_CODE, @P_NAME, @P_CREATED_BY, @P_CREATED_BY);
        SET @O_DEVICE_ID = SCOPE_IDENTITY();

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
        SET @O_DEVICE_ID = NULL;
        SET @O_GATEWAY_USER_ID = NULL;
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-ADM.17: name, switch and USSD capability. Another USSD provider clears the stored PIN (it belongs to the
-- other SIM). Switching the phone off bumps its login's session version and ends its session (DEACTIVATED).
-- 'STALE', 'PROVIDER_NOT_FOUND'.
CREATE OR ALTER PROCEDURE sny.UPDATE_DEVICE
    @P_DEVICE_ID                BIGINT,
    @P_NAME                     NVARCHAR(101),
    @P_IS_ACTIVE                BIT,
    @P_USSD_PROVIDER_ID         BIGINT,
    @P_USSD_PHONE_NUMBER        VARCHAR(21),
    @P_CAN_EXECUTE_PAYOUT       BIT,
    @P_CAN_EXECUTE_NAME_CHECK   BIT,
    @P_ROW_VERSION              INT,
    @P_UPDATED_BY               NVARCHAR(129),
    @O_CURRENT_ROW_VERSION      INT           = NULL OUTPUT,
    @O_REASON                   VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE              NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE           NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    DECLARE @ownTransaction BIT = 0;
    BEGIN TRY
        IF @P_USSD_PROVIDER_ID IS NOT NULL AND NOT EXISTS (SELECT 1 FROM sny.provider WHERE id = @P_USSD_PROVIDER_ID)
        BEGIN
            SET @O_REASON = 'PROVIDER_NOT_FOUND';
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Provider ', @P_USSD_PROVIDER_ID, ' does not exist');
            RETURN;
        END;

        IF @@TRANCOUNT = 0
        BEGIN
            BEGIN TRANSACTION;
            SET @ownTransaction = 1;
        END;

        DECLARE @wasActive BIT;
        DECLARE @oldProviderId BIGINT;
        DECLARE @gatewayUserId BIGINT;
        SELECT @O_CURRENT_ROW_VERSION = rowVersion, @wasActive = isActive, @oldProviderId = ussdProviderId,
               @gatewayUserId = gatewayUserId
        FROM sny.device WITH (UPDLOCK, ROWLOCK)
        WHERE id = @P_DEVICE_ID;

        IF @O_CURRENT_ROW_VERSION IS NULL
        BEGIN
            IF @ownTransaction = 1
                COMMIT TRANSACTION;
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Device ', @P_DEVICE_ID, ' does not exist');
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

        DECLARE @isProviderChanged BIT = CASE
            WHEN @oldProviderId IS NULL AND @P_USSD_PROVIDER_ID IS NULL THEN 0
            WHEN @oldProviderId = @P_USSD_PROVIDER_ID THEN 0
            ELSE 1 END;

        UPDATE sny.device
        SET name = @P_NAME,
            isActive = @P_IS_ACTIVE,
            ussdProviderId = @P_USSD_PROVIDER_ID,
            ussdPhoneNumber = @P_USSD_PHONE_NUMBER,
            canExecutePayout = @P_CAN_EXECUTE_PAYOUT,
            canExecuteNameCheck = @P_CAN_EXECUTE_NAME_CHECK,
            pinEncrypted = CASE WHEN @isProviderChanged = 1 THEN NULL ELSE pinEncrypted END,
            pinKeyVersion = CASE WHEN @isProviderChanged = 1 THEN NULL ELSE pinKeyVersion END,
            updatedAt = SYSUTCDATETIME(),
            updatedBy = @P_UPDATED_BY,
            rowVersion = rowVersion + 1
        WHERE id = @P_DEVICE_ID;
        SET @O_CURRENT_ROW_VERSION = @O_CURRENT_ROW_VERSION + 1;

        IF @wasActive = 1 AND @P_IS_ACTIVE = 0
        BEGIN
            UPDATE sny.gatewayUser
            SET sessionVersion = sessionVersion + 1,
                updatedAt = SYSUTCDATETIME(),
                updatedBy = @P_UPDATED_BY
            WHERE id = @gatewayUserId;

            UPDATE sny.userSession
            SET revokedAt = SYSUTCDATETIME(),
                sessionRevokeReasonCode = 'DEACTIVATED'
            WHERE deviceId = @P_DEVICE_ID
              AND revokedAt IS NULL;
        END;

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

-- U-ADM.18: the PIN of the phone's USSD SIM, encrypted in Java with SNY_PIN_KEY. 'NO_USSD_PROVIDER' when the
-- phone dials for no provider; 'STALE'.
CREATE OR ALTER PROCEDURE sny.SET_DEVICE_PIN
    @P_DEVICE_ID             BIGINT,
    @P_PIN_ENCRYPTED         VARCHAR(401),
    @P_PIN_KEY_VERSION       INT,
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
        UPDATE sny.device
        SET pinEncrypted = @P_PIN_ENCRYPTED,
            pinKeyVersion = @P_PIN_KEY_VERSION,
            updatedAt = SYSUTCDATETIME(),
            updatedBy = @P_UPDATED_BY,
            rowVersion = rowVersion + 1
        WHERE id = @P_DEVICE_ID
          AND rowVersion = @P_ROW_VERSION
          AND ussdProviderId IS NOT NULL;

        IF @@ROWCOUNT = 1
        BEGIN
            SET @O_CURRENT_ROW_VERSION = @P_ROW_VERSION + 1;
            SET @O_STATUS_CODE = '200';
            SET @O_STATUS_MESSAGE = 'OK';
            RETURN;
        END;

        DECLARE @ussdProviderId BIGINT;
        SELECT @O_CURRENT_ROW_VERSION = rowVersion, @ussdProviderId = ussdProviderId
        FROM sny.device WHERE id = @P_DEVICE_ID;
        IF @O_CURRENT_ROW_VERSION IS NULL
        BEGIN
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Device ', @P_DEVICE_ID, ' does not exist');
            RETURN;
        END;
        IF @O_CURRENT_ROW_VERSION <> @P_ROW_VERSION
        BEGIN
            SET @O_REASON = 'STALE';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'Changed by someone else';
            RETURN;
        END;
        SET @O_REASON = 'NO_USSD_PROVIDER';
        SET @O_STATUS_CODE = '422';
        SET @O_STATUS_MESSAGE = 'The phone dials USSD for no provider';
    END TRY
    BEGIN CATCH
        IF @callerTransaction = 1
            THROW;
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-ADM.19: forgets the install the login is bound to; the next sign-in binds the phone that signs in. Binding
-- data is part of the row, so the row version moves on (an operator's edit form reloads). The login's session version
-- is bumped and the phone's session ends (UNBOUND).
CREATE OR ALTER PROCEDURE sny.UNBIND_DEVICE
    @P_DEVICE_ID             BIGINT,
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

        DECLARE @gatewayUserId BIGINT;
        SELECT @O_CURRENT_ROW_VERSION = rowVersion, @gatewayUserId = gatewayUserId
        FROM sny.device WITH (UPDLOCK, ROWLOCK)
        WHERE id = @P_DEVICE_ID;

        IF @O_CURRENT_ROW_VERSION IS NULL
        BEGIN
            IF @ownTransaction = 1
                COMMIT TRANSACTION;
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Device ', @P_DEVICE_ID, ' does not exist');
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

        UPDATE sny.device
        SET installId = NULL,
            boundAt = NULL,
            updatedAt = SYSUTCDATETIME(),
            updatedBy = @P_UPDATED_BY,
            rowVersion = rowVersion + 1
        WHERE id = @P_DEVICE_ID;
        SET @O_CURRENT_ROW_VERSION = @O_CURRENT_ROW_VERSION + 1;

        UPDATE sny.gatewayUser
        SET sessionVersion = sessionVersion + 1,
            updatedAt = SYSUTCDATETIME(),
            updatedBy = @P_UPDATED_BY
        WHERE id = @gatewayUserId;

        UPDATE sny.userSession
        SET revokedAt = SYSUTCDATETIME(),
            sessionRevokeReasonCode = 'UNBOUND'
        WHERE deviceId = @P_DEVICE_ID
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

-- U-ADM.20: replaces the phone's pay-in listen list as a whole. One wallet number of one provider belongs
-- to one phone: 'WALLET_TAKEN' with @O_DEVICE_CODE of the phone that has it; 'PROVIDER_NOT_FOUND'; 'STALE'.
CREATE OR ALTER PROCEDURE sny.REPLACE_DEVICE_PAYIN_PROVIDERS
    @P_DEVICE_ID             BIGINT,
    @P_PROVIDERS             sny.PAYIN_PROVIDER_TVP READONLY,
    @P_ROW_VERSION           INT,
    @P_UPDATED_BY            NVARCHAR(129),
    @O_CURRENT_ROW_VERSION   INT           = NULL OUTPUT,
    @O_DEVICE_CODE           VARCHAR(32)   = NULL OUTPUT,
    @O_REASON                VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE           NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE        NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    DECLARE @ownTransaction BIT = 0;
    BEGIN TRY
        IF EXISTS (SELECT 1 FROM @P_PROVIDERS n WHERE NOT EXISTS (SELECT 1 FROM sny.provider p WHERE p.id = n.providerId))
        BEGIN
            SET @O_REASON = 'PROVIDER_NOT_FOUND';
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = 'A provider of the list does not exist';
            RETURN;
        END;

        IF @@TRANCOUNT = 0
        BEGIN
            BEGIN TRANSACTION;
            SET @ownTransaction = 1;
        END;

        SELECT @O_CURRENT_ROW_VERSION = rowVersion
        FROM sny.device WITH (UPDLOCK, ROWLOCK)
        WHERE id = @P_DEVICE_ID;

        IF @O_CURRENT_ROW_VERSION IS NULL
        BEGIN
            IF @ownTransaction = 1
                COMMIT TRANSACTION;
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Device ', @P_DEVICE_ID, ' does not exist');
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

        SELECT TOP (1) @O_DEVICE_CODE = d.deviceCode
        FROM @P_PROVIDERS n
        JOIN sny.devicePayinProvider dp WITH (UPDLOCK, HOLDLOCK)
            ON dp.providerId = n.providerId AND dp.walletPhoneNumber = n.walletPhoneNumber
        JOIN sny.device d ON d.id = dp.deviceId
        WHERE dp.deviceId <> @P_DEVICE_ID;

        IF @O_DEVICE_CODE IS NOT NULL
        BEGIN
            IF @ownTransaction = 1
                COMMIT TRANSACTION;
            SET @O_REASON = 'WALLET_TAKEN';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'Another phone already receives payments on this number for this provider';
            RETURN;
        END;

        DELETE FROM sny.devicePayinProvider WHERE deviceId = @P_DEVICE_ID;
        INSERT INTO sny.devicePayinProvider (deviceId, providerId, walletPhoneNumber, isActive, updatedBy)
        SELECT @P_DEVICE_ID, providerId, walletPhoneNumber, isActive, @P_UPDATED_BY
        FROM @P_PROVIDERS;

        UPDATE sny.device
        SET updatedAt = SYSUTCDATETIME(),
            updatedBy = @P_UPDATED_BY,
            rowVersion = rowVersion + 1
        WHERE id = @P_DEVICE_ID;
        SET @O_CURRENT_ROW_VERSION = @O_CURRENT_ROW_VERSION + 1;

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

-- U-DEV.01: what the phone may do. RS1 the phone (with the client's code; empty when it is not this
-- client's), RS2 its pay-in providers. Every /device/** call marks the phone seen, so this read also
-- writes lastSeenAt (never rowVersion).
CREATE OR ALTER PROCEDURE sny.GET_DEVICE_PROFILE
    @P_DEVICE_ID       BIGINT,
    @P_CLIENT_ID       BIGINT,
    @O_STATUS_CODE     NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE  NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        UPDATE sny.device
        SET lastSeenAt = SYSUTCDATETIME()
        WHERE id = @P_DEVICE_ID
          AND clientId = @P_CLIENT_ID;

        SELECT d.deviceCode, d.name, c.code AS clientCode, d.ussdProviderId, d.ussdPhoneNumber, d.canExecutePayout,
               d.canExecuteNameCheck, CAST(CASE WHEN d.pinEncrypted IS NULL THEN 0 ELSE 1 END AS BIT) AS isPinSet
        FROM sny.device d
        JOIN sny.client c ON c.id = d.clientId
        WHERE d.id = @P_DEVICE_ID
          AND d.clientId = @P_CLIENT_ID;

        SELECT dp.providerId, dp.walletPhoneNumber
        FROM sny.devicePayinProvider dp
        JOIN sny.device d ON d.id = dp.deviceId
        WHERE dp.deviceId = @P_DEVICE_ID
          AND d.clientId = @P_CLIENT_ID
          AND dp.isActive = 1
        ORDER BY dp.providerId;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-DEV.02: the phone's status and lastSeenAt, without touching rowVersion (an operator's edit is never
-- made stale by a heartbeat), then the same result sets as GET_DEVICE_PROFILE for the profile version.
CREATE OR ALTER PROCEDURE sny.RECORD_HEARTBEAT
    @P_DEVICE_ID          BIGINT,
    @P_CLIENT_ID          BIGINT,
    @P_APP_VERSION        VARCHAR(33),
    @P_BATTERY_PERCENT    TINYINT,
    @P_IS_USSD_READY      BIT,
    @P_IS_SMS_READY       BIT,
    @P_PENDING_SMS_COUNT  INT,
    @O_STATUS_CODE        NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE     NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        UPDATE sny.device
        SET lastSeenAt = SYSUTCDATETIME(),
            appVersion = @P_APP_VERSION,
            batteryPercent = @P_BATTERY_PERCENT,
            isUssdReady = @P_IS_USSD_READY,
            isSmsReady = @P_IS_SMS_READY,
            pendingSmsCount = @P_PENDING_SMS_COUNT
        WHERE id = @P_DEVICE_ID
          AND clientId = @P_CLIENT_ID;

        SELECT d.deviceCode, d.name, c.code AS clientCode, d.ussdProviderId, d.ussdPhoneNumber, d.canExecutePayout,
               d.canExecuteNameCheck, CAST(CASE WHEN d.pinEncrypted IS NULL THEN 0 ELSE 1 END AS BIT) AS isPinSet
        FROM sny.device d
        JOIN sny.client c ON c.id = d.clientId
        WHERE d.id = @P_DEVICE_ID
          AND d.clientId = @P_CLIENT_ID;

        SELECT dp.providerId, dp.walletPhoneNumber
        FROM sny.devicePayinProvider dp
        JOIN sny.device d ON d.id = dp.deviceId
        WHERE dp.deviceId = @P_DEVICE_ID
          AND d.clientId = @P_CLIENT_ID
          AND dp.isActive = 1
        ORDER BY dp.providerId;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO
