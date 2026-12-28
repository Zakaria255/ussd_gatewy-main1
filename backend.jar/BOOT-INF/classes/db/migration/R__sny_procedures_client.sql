-- ============================================================================================================
-- R: gateway procedures of module "client" (U-CLI.01): clients, their callback
-- settings and the providers each client may use. Called by repo/client/*Repo. Conventions as
-- R__sny_procedures_system.sql.
-- Admin writes: the service reads the row before and after through the read procedure of
-- this file, inside the transaction of the write; the write procedure checks @P_ROW_VERSION under an update lock, so
-- the "before" is always the version the operator edited. A refusal sets @O_REASON ('STALE' with
-- @O_CURRENT_ROW_VERSION, 'DUPLICATE_CODE', 'CLIENT_NOT_FOUND', 'PROVIDER_NOT_FOUND') and changes nothing.
-- A caller's transaction is @@TRANCOUNT > 0 or the JDBC driver's IMPLICIT_TRANSACTIONS mode.
-- ============================================================================================================

-- U-ADM.01: every client, by code. The callback secret itself never leaves the database.
CREATE OR ALTER PROCEDURE sny.GET_CLIENTS
    @O_STATUS_CODE     NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE  NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        SELECT c.id, c.code, c.name, c.isActive, c.callbackUrl,
               CAST(CASE WHEN c.callbackSecretEncrypted IS NULL THEN 0 ELSE 1 END AS BIT) AS hasCallbackSecret,
               c.createdAt, c.updatedAt, c.updatedBy, c.rowVersion
        FROM sny.client c
        ORDER BY c.code;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-ADM.02: one client; empty when it does not exist.
CREATE OR ALTER PROCEDURE sny.GET_CLIENT
    @P_CLIENT_ID       BIGINT,
    @O_STATUS_CODE     NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE  NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        SELECT c.id, c.code, c.name, c.isActive, c.callbackUrl,
               CAST(CASE WHEN c.callbackSecretEncrypted IS NULL THEN 0 ELSE 1 END AS BIT) AS hasCallbackSecret,
               c.createdAt, c.updatedAt, c.updatedBy, c.rowVersion
        FROM sny.client c
        WHERE c.id = @P_CLIENT_ID;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-ADM.03: a new active client. 'DUPLICATE_CODE' when the code is taken.
CREATE OR ALTER PROCEDURE sny.INSERT_CLIENT
    @P_CODE            VARCHAR(33),
    @P_NAME            NVARCHAR(129),
    @P_CREATED_BY      NVARCHAR(129),
    @O_CLIENT_ID       BIGINT        = NULL OUTPUT,
    @O_REASON          VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE     NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE  NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF EXISTS (SELECT 1 FROM sny.client WHERE code = @P_CODE)
        BEGIN
            SET @O_REASON = 'DUPLICATE_CODE';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'A client with this code already exists';
            RETURN;
        END;

        INSERT INTO sny.client (code, name, createdBy, updatedBy)
        VALUES (@P_CODE, @P_NAME, @P_CREATED_BY, @P_CREATED_BY);
        SET @O_CLIENT_ID = SCOPE_IDENTITY();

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

-- U-ADM.04: name and switch of a client. Switching a client off bumps the session version of all its users and
-- ends its phones' sessions (DEACTIVATED), so every token of the client stops at its next call.
CREATE OR ALTER PROCEDURE sny.UPDATE_CLIENT
    @P_CLIENT_ID              BIGINT,
    @P_NAME                   NVARCHAR(129),
    @P_IS_ACTIVE              BIT,
    @P_ROW_VERSION            INT,
    @P_UPDATED_BY             NVARCHAR(129),
    @O_CURRENT_ROW_VERSION    INT           = NULL OUTPUT,
    @O_REASON                 VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE            NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE         NVARCHAR(500) = NULL OUTPUT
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
        SELECT @O_CURRENT_ROW_VERSION = rowVersion, @wasActive = isActive
        FROM sny.client WITH (UPDLOCK, ROWLOCK)
        WHERE id = @P_CLIENT_ID;

        IF @O_CURRENT_ROW_VERSION IS NULL
        BEGIN
            IF @ownTransaction = 1
                COMMIT TRANSACTION;
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Client ', @P_CLIENT_ID, ' does not exist');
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

        UPDATE sny.client
        SET name = @P_NAME,
            isActive = @P_IS_ACTIVE,
            updatedAt = SYSUTCDATETIME(),
            updatedBy = @P_UPDATED_BY,
            rowVersion = rowVersion + 1
        WHERE id = @P_CLIENT_ID;
        SET @O_CURRENT_ROW_VERSION = @O_CURRENT_ROW_VERSION + 1;

        IF @wasActive = 1 AND @P_IS_ACTIVE = 0
        BEGIN
            UPDATE sny.gatewayUser
            SET sessionVersion = sessionVersion + 1,
                updatedAt = SYSUTCDATETIME(),
                updatedBy = @P_UPDATED_BY
            WHERE clientId = @P_CLIENT_ID;

            UPDATE s
            SET s.revokedAt = SYSUTCDATETIME(),
                s.sessionRevokeReasonCode = 'DEACTIVATED'
            FROM sny.userSession s
            JOIN sny.device d ON d.id = s.deviceId
            WHERE d.clientId = @P_CLIENT_ID
              AND s.revokedAt IS NULL;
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

-- U-ADM.05: the callback address and, when @P_CALLBACK_SECRET_ENCRYPTED is not NULL, a new secret (encrypted in Java
-- with SNY_CALLBACK_KEY; NULL keeps the stored one). A NULL URL clears the address.
CREATE OR ALTER PROCEDURE sny.UPDATE_CLIENT_CALLBACK
    @P_CLIENT_ID                   BIGINT,
    @P_CALLBACK_URL                NVARCHAR(501),
    @P_CALLBACK_SECRET_ENCRYPTED   VARCHAR(401),
    @P_CALLBACK_KEY_VERSION        INT,
    @P_ROW_VERSION                 INT,
    @P_UPDATED_BY                  NVARCHAR(129),
    @O_CURRENT_ROW_VERSION         INT           = NULL OUTPUT,
    @O_REASON                      VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE                 NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE              NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    BEGIN TRY
        UPDATE sny.client
        SET callbackUrl = @P_CALLBACK_URL,
            callbackSecretEncrypted = ISNULL(@P_CALLBACK_SECRET_ENCRYPTED, callbackSecretEncrypted),
            callbackKeyVersion = CASE WHEN @P_CALLBACK_SECRET_ENCRYPTED IS NULL THEN callbackKeyVersion
                                      ELSE @P_CALLBACK_KEY_VERSION END,
            updatedAt = SYSUTCDATETIME(),
            updatedBy = @P_UPDATED_BY,
            rowVersion = rowVersion + 1
        WHERE id = @P_CLIENT_ID
          AND rowVersion = @P_ROW_VERSION;

        IF @@ROWCOUNT = 1
        BEGIN
            SET @O_CURRENT_ROW_VERSION = @P_ROW_VERSION + 1;
            SET @O_STATUS_CODE = '200';
            SET @O_STATUS_MESSAGE = 'OK';
            RETURN;
        END;

        SELECT @O_CURRENT_ROW_VERSION = rowVersion FROM sny.client WHERE id = @P_CLIENT_ID;
        IF @O_CURRENT_ROW_VERSION IS NULL
        BEGIN
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Client ', @P_CLIENT_ID, ' does not exist');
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

-- U-ADM.06: every provider with the client's link, if any (isLinked = 0 and rowVersion NULL when there is none).
-- '404' when the client does not exist.
CREATE OR ALTER PROCEDURE sny.GET_CLIENT_PROVIDER_LINKS
    @P_CLIENT_ID       BIGINT,
    @O_STATUS_CODE     NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE  NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        IF NOT EXISTS (SELECT 1 FROM sny.client WHERE id = @P_CLIENT_ID)
        BEGIN
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Client ', @P_CLIENT_ID, ' does not exist');
            RETURN;
        END;

        SELECT p.id AS providerId, p.code AS providerCode, p.name AS providerName,
               CAST(CASE WHEN cp.clientId IS NULL THEN 0 ELSE 1 END AS BIT) AS isLinked,
               ISNULL(cp.isPayoutEnabled, 0) AS isPayoutEnabled,
               ISNULL(cp.isPayinEnabled, 0) AS isPayinEnabled,
               ISNULL(cp.isNameCheckEnabled, 0) AS isNameCheckEnabled,
               cp.minAmount, cp.maxAmount, cp.rowVersion
        FROM sny.provider p
        LEFT JOIN sny.clientProvider cp ON cp.providerId = p.id AND cp.clientId = @P_CLIENT_ID
        ORDER BY p.code;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-ADM.07: creates the link (@P_ROW_VERSION NULL) or replaces it (@P_ROW_VERSION = the stored version). A version
-- that does not fit (a link that exists while the caller saw none, or the other way round) is 'STALE'; a stale
-- answer about a link that does not exist leaves @O_CURRENT_ROW_VERSION NULL.
CREATE OR ALTER PROCEDURE sny.SAVE_CLIENT_PROVIDER
    @P_CLIENT_ID               BIGINT,
    @P_PROVIDER_ID             BIGINT,
    @P_IS_PAYOUT_ENABLED       BIT,
    @P_IS_PAYIN_ENABLED        BIT,
    @P_IS_NAME_CHECK_ENABLED   BIT,
    @P_MIN_AMOUNT              DECIMAL(28,8),
    @P_MAX_AMOUNT              DECIMAL(28,8),
    @P_ROW_VERSION             INT,
    @P_UPDATED_BY              NVARCHAR(129),
    @O_CURRENT_ROW_VERSION     INT           = NULL OUTPUT,
    @O_REASON                  VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE             NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE          NVARCHAR(500) = NULL OUTPUT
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
        IF NOT EXISTS (SELECT 1 FROM sny.provider WHERE id = @P_PROVIDER_ID)
        BEGIN
            SET @O_REASON = 'PROVIDER_NOT_FOUND';
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Provider ', @P_PROVIDER_ID, ' does not exist');
            RETURN;
        END;

        IF @@TRANCOUNT = 0
        BEGIN
            BEGIN TRANSACTION;
            SET @ownTransaction = 1;
        END;

        -- HOLDLOCK: two first links of the same pair take turns, so the second one sees the first
        SELECT @O_CURRENT_ROW_VERSION = rowVersion
        FROM sny.clientProvider WITH (UPDLOCK, HOLDLOCK)
        WHERE clientId = @P_CLIENT_ID AND providerId = @P_PROVIDER_ID;

        IF (@O_CURRENT_ROW_VERSION IS NULL AND @P_ROW_VERSION IS NOT NULL)
           OR (@O_CURRENT_ROW_VERSION IS NOT NULL AND (@P_ROW_VERSION IS NULL OR @P_ROW_VERSION <> @O_CURRENT_ROW_VERSION))
        BEGIN
            IF @ownTransaction = 1
                COMMIT TRANSACTION;
            SET @O_REASON = 'STALE';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'Changed by someone else';
            RETURN;
        END;

        IF @O_CURRENT_ROW_VERSION IS NULL
        BEGIN
            INSERT INTO sny.clientProvider (clientId, providerId, isPayoutEnabled, isPayinEnabled, isNameCheckEnabled,
                                            minAmount, maxAmount, updatedBy)
            VALUES (@P_CLIENT_ID, @P_PROVIDER_ID, @P_IS_PAYOUT_ENABLED, @P_IS_PAYIN_ENABLED, @P_IS_NAME_CHECK_ENABLED,
                    @P_MIN_AMOUNT, @P_MAX_AMOUNT, @P_UPDATED_BY);
            SET @O_CURRENT_ROW_VERSION = 1;
        END
        ELSE
        BEGIN
            UPDATE sny.clientProvider
            SET isPayoutEnabled = @P_IS_PAYOUT_ENABLED,
                isPayinEnabled = @P_IS_PAYIN_ENABLED,
                isNameCheckEnabled = @P_IS_NAME_CHECK_ENABLED,
                minAmount = @P_MIN_AMOUNT,
                maxAmount = @P_MAX_AMOUNT,
                updatedAt = SYSUTCDATETIME(),
                updatedBy = @P_UPDATED_BY,
                rowVersion = rowVersion + 1
            WHERE clientId = @P_CLIENT_ID AND providerId = @P_PROVIDER_ID;
            SET @O_CURRENT_ROW_VERSION = @O_CURRENT_ROW_VERSION + 1;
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

-- U-CLI.01: the active providers linked to the client, with its switches and limits and how
-- many of its phones were seen within @P_ONLINE_SECONDS that can dial pay-outs for the provider and that
-- listen for its pay-ins. A phone counts only when the phone and its login are active.
CREATE OR ALTER PROCEDURE sny.GET_CLIENT_PROVIDERS
    @P_CLIENT_ID       BIGINT,
    @P_ONLINE_SECONDS  INT,
    @O_STATUS_CODE     NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE  NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        DECLARE @onlineSince DATETIME2(3) = DATEADD(SECOND, -@P_ONLINE_SECONDS, SYSUTCDATETIME());

        SELECT p.code AS providerCode, p.name, p.currencyCode, cp.isPayoutEnabled, cp.isPayinEnabled,
               cp.isNameCheckEnabled, cp.minAmount, cp.maxAmount,
               (SELECT COUNT(*)
                FROM sny.device d
                JOIN sny.gatewayUser u ON u.id = d.gatewayUserId
                WHERE d.clientId = @P_CLIENT_ID AND d.isActive = 1 AND u.isActive = 1
                  AND d.ussdProviderId = p.id AND d.canExecutePayout = 1
                  AND d.lastSeenAt >= @onlineSince) AS payoutPhonesOnline,
               (SELECT COUNT(*)
                FROM sny.device d
                JOIN sny.gatewayUser u ON u.id = d.gatewayUserId
                JOIN sny.devicePayinProvider dp ON dp.deviceId = d.id
                WHERE d.clientId = @P_CLIENT_ID AND d.isActive = 1 AND u.isActive = 1
                  AND dp.providerId = p.id AND dp.isActive = 1
                  AND d.lastSeenAt >= @onlineSince) AS payinPhonesOnline
        FROM sny.clientProvider cp
        JOIN sny.provider p ON p.id = cp.providerId
        WHERE cp.clientId = @P_CLIENT_ID
          AND p.isActive = 1
        ORDER BY p.code;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO
