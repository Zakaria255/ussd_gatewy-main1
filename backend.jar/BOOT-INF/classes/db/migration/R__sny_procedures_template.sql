-- ============================================================================================================
-- R: gateway procedures of module "template" (U-ADM.28–30): message
-- templates. Called by repo/template/TemplateRepo. Conventions as R__sny_procedures_client.sql. TemplateValidator
-- checks the fields and the pattern in Java first; the table's constraints are the last line (CK_messageTemplate_*,
-- the type and channel pair). Refusals in @O_REASON: 'STALE', 'DUPLICATE_CODE', 'PROVIDER_NOT_FOUND'.
-- ============================================================================================================

-- U-ADM.28, the template cache (active only) and one template (@P_TEMPLATE_ID). Every filter is optional. Ordered by
-- provider, channel, priority and id: the order in which TemplateMatcher tries them.
CREATE OR ALTER PROCEDURE sny.GET_TEMPLATES
    @P_PROVIDER_ID         BIGINT,
    @P_CHANNEL_CODE        VARCHAR(32),
    @P_MESSAGE_TYPE_CODE   VARCHAR(32),
    @P_IS_ACTIVE           BIT,
    @P_TEMPLATE_ID         BIGINT,
    @O_STATUS_CODE         NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE      NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        SELECT t.id, t.providerId, p.code AS providerCode, t.messageChannelCode, t.messageTypeCode, t.code, t.name,
               t.senderId, t.flowTypeCode, t.matchText, t.regexPattern, t.failureReasonCode, t.isRetryable,
               t.priority, t.isActive, t.updatedAt, t.updatedBy, t.rowVersion
        FROM sny.messageTemplate t
        JOIN sny.provider p ON p.id = t.providerId
        WHERE (@P_PROVIDER_ID IS NULL OR t.providerId = @P_PROVIDER_ID)
          AND (@P_CHANNEL_CODE IS NULL OR t.messageChannelCode = CAST(@P_CHANNEL_CODE AS VARCHAR(32)))
          AND (@P_MESSAGE_TYPE_CODE IS NULL OR t.messageTypeCode = CAST(@P_MESSAGE_TYPE_CODE AS VARCHAR(32)))
          AND (@P_IS_ACTIVE IS NULL OR t.isActive = @P_IS_ACTIVE)
          AND (@P_TEMPLATE_ID IS NULL OR t.id = @P_TEMPLATE_ID)
        ORDER BY t.providerId, t.messageChannelCode, t.priority, t.id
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

-- U-ADM.29: a new template.
CREATE OR ALTER PROCEDURE sny.INSERT_TEMPLATE
    @P_PROVIDER_ID          BIGINT,
    @P_CHANNEL_CODE         VARCHAR(33),
    @P_MESSAGE_TYPE_CODE    VARCHAR(33),
    @P_CODE                 VARCHAR(65),
    @P_NAME                 NVARCHAR(101),
    @P_SENDER_ID            VARCHAR(33),
    @P_FLOW_TYPE_CODE       VARCHAR(33),
    @P_MATCH_TEXT           NVARCHAR(201),
    @P_REGEX_PATTERN        NVARCHAR(1001),
    @P_FAILURE_REASON_CODE  VARCHAR(33),
    @P_IS_RETRYABLE         BIT,
    @P_PRIORITY             INT,
    @P_IS_ACTIVE            BIT,
    @P_CREATED_BY           NVARCHAR(129),
    @O_TEMPLATE_ID          BIGINT        = NULL OUTPUT,
    @O_REASON               VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE          NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE       NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF NOT EXISTS (SELECT 1 FROM sny.provider WHERE id = @P_PROVIDER_ID)
        BEGIN
            SET @O_REASON = 'PROVIDER_NOT_FOUND';
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Provider ', @P_PROVIDER_ID, ' does not exist');
            RETURN;
        END;
        IF EXISTS (SELECT 1 FROM sny.messageTemplate WHERE providerId = @P_PROVIDER_ID AND code = @P_CODE)
        BEGIN
            SET @O_REASON = 'DUPLICATE_CODE';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'A template with this code already exists for the provider';
            RETURN;
        END;

        INSERT INTO sny.messageTemplate (providerId, messageChannelCode, messageTypeCode, code, name, senderId,
                                         flowTypeCode, matchText, regexPattern, failureReasonCode, isRetryable,
                                         priority, isActive, createdBy, updatedBy)
        VALUES (@P_PROVIDER_ID, @P_CHANNEL_CODE, @P_MESSAGE_TYPE_CODE, @P_CODE, @P_NAME, @P_SENDER_ID,
                @P_FLOW_TYPE_CODE, @P_MATCH_TEXT, @P_REGEX_PATTERN, @P_FAILURE_REASON_CODE, @P_IS_RETRYABLE,
                @P_PRIORITY, @P_IS_ACTIVE, @P_CREATED_BY, @P_CREATED_BY);
        SET @O_TEMPLATE_ID = SCOPE_IDENTITY();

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

-- U-ADM.30: every field but the provider and the code.
CREATE OR ALTER PROCEDURE sny.UPDATE_TEMPLATE
    @P_TEMPLATE_ID          BIGINT,
    @P_CHANNEL_CODE         VARCHAR(33),
    @P_MESSAGE_TYPE_CODE    VARCHAR(33),
    @P_NAME                 NVARCHAR(101),
    @P_SENDER_ID            VARCHAR(33),
    @P_FLOW_TYPE_CODE       VARCHAR(33),
    @P_MATCH_TEXT           NVARCHAR(201),
    @P_REGEX_PATTERN        NVARCHAR(1001),
    @P_FAILURE_REASON_CODE  VARCHAR(33),
    @P_IS_RETRYABLE         BIT,
    @P_PRIORITY             INT,
    @P_IS_ACTIVE            BIT,
    @P_ROW_VERSION          INT,
    @P_UPDATED_BY           NVARCHAR(129),
    @O_CURRENT_ROW_VERSION  INT           = NULL OUTPUT,
    @O_REASON               VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE          NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE       NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    BEGIN TRY
        UPDATE sny.messageTemplate
        SET messageChannelCode = @P_CHANNEL_CODE,
            messageTypeCode = @P_MESSAGE_TYPE_CODE,
            name = @P_NAME,
            senderId = @P_SENDER_ID,
            flowTypeCode = @P_FLOW_TYPE_CODE,
            matchText = @P_MATCH_TEXT,
            regexPattern = @P_REGEX_PATTERN,
            failureReasonCode = @P_FAILURE_REASON_CODE,
            isRetryable = @P_IS_RETRYABLE,
            priority = @P_PRIORITY,
            isActive = @P_IS_ACTIVE,
            updatedAt = SYSUTCDATETIME(),
            updatedBy = @P_UPDATED_BY,
            rowVersion = rowVersion + 1
        WHERE id = @P_TEMPLATE_ID
          AND rowVersion = @P_ROW_VERSION;

        IF @@ROWCOUNT = 1
        BEGIN
            SET @O_CURRENT_ROW_VERSION = @P_ROW_VERSION + 1;
            SET @O_STATUS_CODE = '200';
            SET @O_STATUS_MESSAGE = 'OK';
            RETURN;
        END;

        SELECT @O_CURRENT_ROW_VERSION = rowVersion FROM sny.messageTemplate WHERE id = @P_TEMPLATE_ID;
        IF @O_CURRENT_ROW_VERSION IS NULL
        BEGIN
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Template ', @P_TEMPLATE_ID, ' does not exist');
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
