-- ============================================================================================================
-- R: gateway procedures of module "provider" (U-ADM.21–23): the mobile-money providers.
-- Called by repo/provider/ProviderRepo. Conventions as R__sny_procedures_client.sql (the service reads the row
-- before and after inside the write transaction; refusals in @O_REASON: 'STALE', 'DUPLICATE_CODE').
-- ============================================================================================================

-- U-ADM.21 and the provider cache: every provider, by code. smsSenderIds is the comma-separated list as stored.
CREATE OR ALTER PROCEDURE sny.GET_PROVIDERS
    @O_STATUS_CODE     NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE  NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        SELECT id, code, name, currencyCode, smsSenderIds, phoneCountryPrefix, localNumberLength, amountDecimals,
               payinDialTemplate, payinInstructions, isActive, updatedAt, updatedBy, rowVersion
        FROM sny.provider
        ORDER BY code;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-ADM.22: a new provider. 'DUPLICATE_CODE' when the code is taken.
CREATE OR ALTER PROCEDURE sny.INSERT_PROVIDER
    @P_CODE                  VARCHAR(33),
    @P_NAME                  NVARCHAR(101),
    @P_CURRENCY_CODE         VARCHAR(11),
    @P_SMS_SENDER_IDS        NVARCHAR(201),
    @P_PHONE_COUNTRY_PREFIX  VARCHAR(9),
    @P_LOCAL_NUMBER_LENGTH   TINYINT,
    @P_AMOUNT_DECIMALS       TINYINT,
    @P_PAYIN_DIAL_TEMPLATE   NVARCHAR(201),
    @P_PAYIN_INSTRUCTIONS    NVARCHAR(1001),
    @P_IS_ACTIVE             BIT,
    @P_CREATED_BY            NVARCHAR(129),
    @O_PROVIDER_ID           BIGINT        = NULL OUTPUT,
    @O_REASON                VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE           NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE        NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF EXISTS (SELECT 1 FROM sny.provider WHERE code = @P_CODE)
        BEGIN
            SET @O_REASON = 'DUPLICATE_CODE';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'A provider with this code already exists';
            RETURN;
        END;

        INSERT INTO sny.provider (code, name, currencyCode, smsSenderIds, phoneCountryPrefix, localNumberLength,
                                  amountDecimals, payinDialTemplate, payinInstructions, isActive, createdBy, updatedBy)
        VALUES (@P_CODE, @P_NAME, @P_CURRENCY_CODE, @P_SMS_SENDER_IDS, @P_PHONE_COUNTRY_PREFIX, @P_LOCAL_NUMBER_LENGTH,
                @P_AMOUNT_DECIMALS, @P_PAYIN_DIAL_TEMPLATE, @P_PAYIN_INSTRUCTIONS, @P_IS_ACTIVE, @P_CREATED_BY,
                @P_CREATED_BY);
        SET @O_PROVIDER_ID = SCOPE_IDENTITY();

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

-- U-ADM.23: every field but the code.
CREATE OR ALTER PROCEDURE sny.UPDATE_PROVIDER
    @P_PROVIDER_ID           BIGINT,
    @P_NAME                  NVARCHAR(101),
    @P_CURRENCY_CODE         VARCHAR(11),
    @P_SMS_SENDER_IDS        NVARCHAR(201),
    @P_PHONE_COUNTRY_PREFIX  VARCHAR(9),
    @P_LOCAL_NUMBER_LENGTH   TINYINT,
    @P_AMOUNT_DECIMALS       TINYINT,
    @P_PAYIN_DIAL_TEMPLATE   NVARCHAR(201),
    @P_PAYIN_INSTRUCTIONS    NVARCHAR(1001),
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
    BEGIN TRY
        UPDATE sny.provider
        SET name = @P_NAME,
            currencyCode = @P_CURRENCY_CODE,
            smsSenderIds = @P_SMS_SENDER_IDS,
            phoneCountryPrefix = @P_PHONE_COUNTRY_PREFIX,
            localNumberLength = @P_LOCAL_NUMBER_LENGTH,
            amountDecimals = @P_AMOUNT_DECIMALS,
            payinDialTemplate = @P_PAYIN_DIAL_TEMPLATE,
            payinInstructions = @P_PAYIN_INSTRUCTIONS,
            isActive = @P_IS_ACTIVE,
            updatedAt = SYSUTCDATETIME(),
            updatedBy = @P_UPDATED_BY,
            rowVersion = rowVersion + 1
        WHERE id = @P_PROVIDER_ID
          AND rowVersion = @P_ROW_VERSION;

        IF @@ROWCOUNT = 1
        BEGIN
            SET @O_CURRENT_ROW_VERSION = @P_ROW_VERSION + 1;
            SET @O_STATUS_CODE = '200';
            SET @O_STATUS_MESSAGE = 'OK';
            RETURN;
        END;

        SELECT @O_CURRENT_ROW_VERSION = rowVersion FROM sny.provider WHERE id = @P_PROVIDER_ID;
        IF @O_CURRENT_ROW_VERSION IS NULL
        BEGIN
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Provider ', @P_PROVIDER_ID, ' does not exist');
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
