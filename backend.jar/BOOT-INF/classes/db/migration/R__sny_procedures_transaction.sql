-- ============================================================================================================
-- R: gateway procedures of module "transaction" (U-CLI.02, 04–06, U-ADM.35–37,
-- U-ADM.40): create a pay-out or a name check, read and
-- search transactions, settle the ones in manual review, the expiry job and the dashboard. Called by
-- repo/transaction/*Repo. Conventions as R__sny_procedures_client.sql. Every status move is a conditional update
-- and every move to a final state writes its callback row in the same transaction (QUEUE_CALLBACKS);
-- the procedures that make rows final therefore run only inside the caller's transaction, where the service stores the
-- callback bodies before it commits. The commit-step rule is sny.JOB_END_STATE (R__sny_procedures_job.sql).
-- ============================================================================================================

-- One transaction as every read shows it (Transaction, AdminTransaction): the row with the codes
-- and names of what it points at. Read only by the procedures of this file.
CREATE OR ALTER VIEW sny.transactionView
AS
SELECT t.id, t.transactionReference, t.clientId, c.code AS clientCode, t.clientReference, t.transactionTypeCode,
       t.transactionStatusCode, ts.isFinal, t.providerId, p.code AS providerCode, t.ussdFlowId, f.code AS flowCode,
       t.deviceId, d.deviceCode, t.amount, t.currencyCode, t.customerPhone, t.cashierPhone, t.dialString,
       t.payinInstructions, t.recipientName, t.providerReference, t.description, t.attemptCount, t.commitHandedAt,
       t.claimedAt,
       t.lastDeviceActivityAt, t.failureReasonCode, fr.name AS failureMessage, t.failureDetail, t.expiresAt,
       t.completedAt, t.resolvedBy, t.resolutionNote, t.createdAt, t.rowVersion
FROM sny.gatewayTransaction t
JOIN sny.client c ON c.id = t.clientId
JOIN sny.transactionStatus ts ON ts.code = t.transactionStatusCode
JOIN sny.provider p ON p.id = t.providerId
LEFT JOIN sny.ussdFlow f ON f.id = t.ussdFlowId
LEFT JOIN sny.device d ON d.id = t.deviceId
LEFT JOIN sny.failureReason fr ON fr.code = t.failureReasonCode;
GO

-- U-CLI.02 / U-CLI.03 / U-CLI.04: creates a QUEUED pay-out or name check, or an
-- AWAITING_PAYMENT pay-in, idempotent by (clientId, clientReference). The same reference with the same
-- @P_REQUEST_HASH answers the first row again (@O_IS_REPLAY = 1, even when the provider was switched off since); another
-- hash is 'HASH_MISMATCH'. Then, in this order: 'PROVIDER_NOT_ENABLED' (provider off, not linked, or the direction
-- switched off), 'AMOUNT_OUT_OF_RANGE' (pay-out and pay-in; @O_MIN_AMOUNT / @O_MAX_AMOUNT), 'NO_FLOW' (pay-out and
-- name check: no default active flow of the type), 'NO_GUIDE' (pay-in: the provider has neither a dial template nor
-- instructions), 'NO_PHONE'. A pay-out or name check needs an active phone of the client with an active login that may
-- run the type for the provider. A pay-in is bound to a cashier here: among the client's active phones with an
-- active login, an active listen row for the provider and lastSeenAt within @P_ONLINE_SECONDS, the one with the fewest
-- AWAITING_PAYMENT pay-ins, then the lowest id. The candidate phones are locked (UPDLOCK) until the row is written, so
-- parallel creates of one client see each other's pay-ins and spread evenly. The pay-in stores the phone, its wallet
-- number and the provider's texts with {CASHIER_PHONE} (the wallet number in local form: its last localNumberLength
-- digits), {AMOUNT} (@P_AMOUNT_TEXT, formatted by the service) and {CURRENCY} filled in. Parallel creates
-- with one reference: the unique index lets one insert win and the others answer its row.
CREATE OR ALTER PROCEDURE sny.INSERT_GATEWAY_TRANSACTION
    @P_CLIENT_ID              BIGINT,
    @P_CLIENT_REFERENCE       VARCHAR(101),
    @P_REQUEST_HASH           CHAR(64),
    @P_TRANSACTION_TYPE_CODE  VARCHAR(33),
    @P_PROVIDER_ID            BIGINT,
    @P_AMOUNT                 DECIMAL(28,8),
    @P_AMOUNT_TEXT            VARCHAR(41),
    @P_CURRENCY_CODE          VARCHAR(11),
    @P_CUSTOMER_PHONE         VARCHAR(21),
    @P_DESCRIPTION            NVARCHAR(301),
    @P_EXPIRY_MINUTES         INT,
    @P_MAX_ATTEMPTS           INT,
    @P_ONLINE_SECONDS         INT,
    @P_CREATED_BY             NVARCHAR(129),
    @O_TRANSACTION_ID         BIGINT        = NULL OUTPUT,
    @O_IS_REPLAY              BIT           = NULL OUTPUT,
    @O_REASON                 VARCHAR(32)   = NULL OUTPUT,
    @O_MIN_AMOUNT             DECIMAL(28,8) = NULL OUTPUT,
    @O_MAX_AMOUNT             DECIMAL(28,8) = NULL OUTPUT,
    @O_STATUS_CODE            NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE         NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    DECLARE @ownTransaction BIT = 0;
    BEGIN TRY
        -- outputs start empty: a no-row SELECT below must not keep a value the caller passed in
        SET @O_TRANSACTION_ID = NULL;
        SET @O_IS_REPLAY = 0;
        SET @O_REASON = NULL;
        DECLARE @existingHash CHAR(64);
        SELECT @O_TRANSACTION_ID = id, @existingHash = requestHash
        FROM sny.gatewayTransaction
        WHERE clientId = @P_CLIENT_ID
          AND clientReference = @P_CLIENT_REFERENCE;
        IF @O_TRANSACTION_ID IS NOT NULL
            GOTO answerExisting;

        DECLARE @isPayout BIT = CASE WHEN @P_TRANSACTION_TYPE_CODE = 'PAYOUT' THEN 1 ELSE 0 END;
        DECLARE @isPayin BIT = CASE WHEN @P_TRANSACTION_TYPE_CODE = 'PAYIN' THEN 1 ELSE 0 END;
        DECLARE @isEnabled BIT = 0;
        DECLARE @dialTemplate NVARCHAR(200), @instructionsTemplate NVARCHAR(1000), @localNumberLength INT;
        SELECT @isEnabled = CASE WHEN @isPayout = 1 THEN cp.isPayoutEnabled
                                 WHEN @isPayin = 1 THEN cp.isPayinEnabled
                                 ELSE cp.isNameCheckEnabled END,
               @O_MIN_AMOUNT = cp.minAmount,
               @O_MAX_AMOUNT = cp.maxAmount,
               @dialTemplate = p.payinDialTemplate,
               @instructionsTemplate = p.payinInstructions,
               @localNumberLength = p.localNumberLength
        FROM sny.clientProvider cp
        JOIN sny.provider p ON p.id = cp.providerId
        WHERE cp.clientId = @P_CLIENT_ID
          AND cp.providerId = @P_PROVIDER_ID
          AND p.isActive = 1;
        IF @isEnabled = 0
        BEGIN
            SET @O_REASON = 'PROVIDER_NOT_ENABLED';
            SET @O_STATUS_CODE = '400';
            SET @O_STATUS_MESSAGE = 'This provider is not enabled for the client';
            RETURN;
        END;
        IF @P_AMOUNT IS NOT NULL
           AND ((@O_MIN_AMOUNT IS NOT NULL AND @P_AMOUNT < @O_MIN_AMOUNT)
                OR (@O_MAX_AMOUNT IS NOT NULL AND @P_AMOUNT > @O_MAX_AMOUNT))
        BEGIN
            SET @O_REASON = 'AMOUNT_OUT_OF_RANGE';
            SET @O_STATUS_CODE = '400';
            SET @O_STATUS_MESSAGE = 'Amount is outside the allowed range for this provider';
            RETURN;
        END;

        DECLARE @flowId BIGINT;
        IF @isPayin = 0
        BEGIN
            SELECT @flowId = id
            FROM sny.ussdFlow
            WHERE providerId = @P_PROVIDER_ID
              AND flowTypeCode = @P_TRANSACTION_TYPE_CODE
              AND isDefault = 1
              AND isActive = 1;
            IF @flowId IS NULL
            BEGIN
                SET @O_REASON = 'NO_FLOW';
                SET @O_STATUS_CODE = '400';
                SET @O_STATUS_MESSAGE = 'No USSD flow is configured for this provider';
                RETURN;
            END;

            IF NOT EXISTS (SELECT 1
                           FROM sny.device d
                           JOIN sny.gatewayUser u ON u.id = d.gatewayUserId
                           WHERE d.clientId = @P_CLIENT_ID
                             AND d.ussdProviderId = @P_PROVIDER_ID
                             AND d.isActive = 1
                             AND u.isActive = 1
                             AND ((@isPayout = 1 AND d.canExecutePayout = 1)
                                  OR (@isPayout = 0 AND d.canExecuteNameCheck = 1)))
            BEGIN
                SET @O_REASON = 'NO_PHONE';
                SET @O_STATUS_CODE = '400';
                SET @O_STATUS_MESSAGE = 'No cashier phone is available for this provider right now';
                RETURN;
            END;
        END;
        IF @isPayin = 1 AND @dialTemplate IS NULL AND @instructionsTemplate IS NULL
        BEGIN
            SET @O_REASON = 'NO_GUIDE';
            SET @O_STATUS_CODE = '400';
            SET @O_STATUS_MESSAGE = 'This provider has no pay-in guide';
            RETURN;
        END;

        BEGIN TRY
            IF @@TRANCOUNT = 0
            BEGIN
                BEGIN TRANSACTION;
                SET @ownTransaction = 1;
            END;

            DECLARE @deviceId BIGINT, @cashierPhone VARCHAR(20), @dialString NVARCHAR(200),
                    @payinInstructions NVARCHAR(2000);
            IF @isPayin = 1
            BEGIN
                DECLARE @onlineSince DATETIME2(3) = DATEADD(SECOND, -@P_ONLINE_SECONDS, SYSUTCDATETIME());
                DECLARE @candidates TABLE (deviceId BIGINT PRIMARY KEY, walletPhoneNumber VARCHAR(20));

                -- the lock that spreads parallel creates: the next create of this client waits here
                INSERT INTO @candidates (deviceId, walletPhoneNumber)
                SELECT d.id, dp.walletPhoneNumber
                FROM sny.device d WITH (UPDLOCK, ROWLOCK)
                JOIN sny.gatewayUser u ON u.id = d.gatewayUserId
                JOIN sny.devicePayinProvider dp ON dp.deviceId = d.id AND dp.providerId = @P_PROVIDER_ID
                WHERE d.clientId = @P_CLIENT_ID
                  AND d.isActive = 1
                  AND u.isActive = 1
                  AND dp.isActive = 1
                  AND d.lastSeenAt >= @onlineSince;

                SELECT TOP (1) @deviceId = c.deviceId, @cashierPhone = c.walletPhoneNumber
                FROM @candidates c
                CROSS APPLY (SELECT COUNT(*) AS openPayins
                             FROM sny.gatewayTransaction t
                             WHERE t.deviceId = c.deviceId
                               AND t.transactionStatusCode = 'AWAITING_PAYMENT'
                               AND t.transactionTypeCode = 'PAYIN') AS phoneLoad
                ORDER BY phoneLoad.openPayins, c.deviceId;

                IF @deviceId IS NULL
                BEGIN
                    IF @ownTransaction = 1 AND @@TRANCOUNT > 0
                        ROLLBACK TRANSACTION;
                    SET @O_REASON = 'NO_PHONE';
                    SET @O_STATUS_CODE = '400';
                    SET @O_STATUS_MESSAGE = 'No cashier phone is available for this provider right now';
                    RETURN;
                END;

                DECLARE @localCashierPhone VARCHAR(20) = RIGHT(@cashierPhone, @localNumberLength);
                SET @dialString = REPLACE(REPLACE(REPLACE(@dialTemplate, '{CASHIER_PHONE}', @localCashierPhone),
                                                  '{AMOUNT}', @P_AMOUNT_TEXT), '{CURRENCY}', @P_CURRENCY_CODE);
                SET @payinInstructions = REPLACE(REPLACE(REPLACE(@instructionsTemplate, '{CASHIER_PHONE}',
                                                                 @localCashierPhone),
                                                         '{AMOUNT}', @P_AMOUNT_TEXT), '{CURRENCY}', @P_CURRENCY_CODE);
            END;

            -- one clock reading for both, so the lifetime is exactly @P_EXPIRY_MINUTES
            DECLARE @now DATETIME2(3) = SYSUTCDATETIME();
            INSERT INTO sny.gatewayTransaction (clientId, clientReference, requestHash, transactionTypeCode,
                                                transactionStatusCode, providerId, ussdFlowId, deviceId, amount,
                                                currencyCode, customerPhone, cashierPhone, dialString,
                                                payinInstructions, description, maxAttempts, expiresAt, createdAt,
                                                createdBy, updatedAt)
            VALUES (@P_CLIENT_ID, @P_CLIENT_REFERENCE, @P_REQUEST_HASH, @P_TRANSACTION_TYPE_CODE,
                    CASE WHEN @isPayin = 1 THEN 'AWAITING_PAYMENT' ELSE 'QUEUED' END,
                    @P_PROVIDER_ID, @flowId, @deviceId, @P_AMOUNT, @P_CURRENCY_CODE, @P_CUSTOMER_PHONE, @cashierPhone,
                    @dialString, @payinInstructions, @P_DESCRIPTION, @P_MAX_ATTEMPTS,
                    DATEADD(MINUTE, @P_EXPIRY_MINUTES, @now), @now, @P_CREATED_BY, @now);
            SET @O_TRANSACTION_ID = SCOPE_IDENTITY();

            IF @ownTransaction = 1
                COMMIT TRANSACTION;
            SET @ownTransaction = 0;
        END TRY
        BEGIN CATCH
            IF @ownTransaction = 1 AND @@TRANCOUNT > 0
                ROLLBACK TRANSACTION;
            SET @ownTransaction = 0;
            -- a parallel create with the same reference won: answer its row
            IF ERROR_NUMBER() NOT IN (2601, 2627) OR @callerTransaction = 1
                THROW;
            SELECT @O_TRANSACTION_ID = id, @existingHash = requestHash
            FROM sny.gatewayTransaction
            WHERE clientId = @P_CLIENT_ID
              AND clientReference = @P_CLIENT_REFERENCE;
            GOTO answerExisting;
        END CATCH

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
        RETURN;

answerExisting:
        IF @existingHash <> @P_REQUEST_HASH
        BEGIN
            SET @O_REASON = 'HASH_MISMATCH';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'This client reference was already used with a different request';
            RETURN;
        END;
        SET @O_IS_REPLAY = 1;
        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        IF @callerTransaction = 1
            THROW;
        IF @ownTransaction = 1 AND @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        SET @O_TRANSACTION_ID = NULL;
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-CLI.05 / U-ADM.36 / the name-check wait: one transaction (RS1, sny.transactionView columns) by id or by
-- reference; with @P_CLIENT_ID only that client's (another client's row is simply not found).
CREATE OR ALTER PROCEDURE sny.GET_TRANSACTION
    @P_TRANSACTION_ID         BIGINT,
    @P_TRANSACTION_REFERENCE  VARCHAR(20),
    @P_CLIENT_ID              BIGINT,
    @O_STATUS_CODE            NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE         NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        SELECT v.*
        FROM sny.transactionView v
        WHERE (@P_TRANSACTION_ID IS NULL OR v.id = @P_TRANSACTION_ID)
          AND (@P_TRANSACTION_REFERENCE IS NULL OR v.transactionReference = @P_TRANSACTION_REFERENCE)
          AND (@P_TRANSACTION_ID IS NOT NULL OR @P_TRANSACTION_REFERENCE IS NOT NULL)
          AND (@P_CLIENT_ID IS NULL OR v.clientId = @P_CLIENT_ID)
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

-- U-CLI.06 (with @P_CLIENT_ID of the token) and U-ADM.35: one page of transactions. Every filter is optional; the
-- service sets the window (from inclusive, to exclusive). @P_REFERENCE matches the transaction or the client
-- reference; @P_STATUSES is a comma-separated list of status codes. @P_SORT one of 'createdAt,DESC', 'createdAt,ASC',
-- 'amount,ASC', 'amount,DESC'. RS1 the page (sny.transactionView columns), RS2 the total.
CREATE OR ALTER PROCEDURE sny.SEARCH_TRANSACTIONS
    @P_CLIENT_ID              BIGINT,
    @P_REFERENCE              VARCHAR(100),
    @P_CLIENT_REFERENCE       VARCHAR(100),
    @P_TRANSACTION_TYPE_CODE  VARCHAR(32),
    @P_STATUSES               VARCHAR(400),
    @P_PROVIDER_ID            BIGINT,
    @P_PROVIDER_CODE          VARCHAR(32),
    @P_DEVICE_ID              BIGINT,
    @P_CUSTOMER_PHONE         VARCHAR(20),
    @P_FROM                   DATETIME2(3),
    @P_TO                     DATETIME2(3),
    @P_SORT                   VARCHAR(32),
    @P_OFFSET                 INT,
    @P_SIZE                   INT,
    @O_STATUS_CODE            NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE         NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        DECLARE @matching TABLE (id BIGINT PRIMARY KEY, createdAt DATETIME2(3), amount DECIMAL(28,8));

        INSERT INTO @matching (id, createdAt, amount)
        SELECT t.id, t.createdAt, t.amount
        FROM sny.gatewayTransaction t
        JOIN sny.provider p ON p.id = t.providerId
        WHERE (@P_CLIENT_ID IS NULL OR t.clientId = @P_CLIENT_ID)
          AND (@P_REFERENCE IS NULL OR t.transactionReference = @P_REFERENCE OR t.clientReference = @P_REFERENCE)
          AND (@P_CLIENT_REFERENCE IS NULL OR t.clientReference = @P_CLIENT_REFERENCE)
          AND (@P_TRANSACTION_TYPE_CODE IS NULL OR t.transactionTypeCode = @P_TRANSACTION_TYPE_CODE)
          AND (@P_STATUSES IS NULL
               OR t.transactionStatusCode IN (SELECT CAST(value AS VARCHAR(32)) FROM STRING_SPLIT(@P_STATUSES, ',')))
          AND (@P_PROVIDER_ID IS NULL OR t.providerId = @P_PROVIDER_ID)
          AND (@P_PROVIDER_CODE IS NULL OR p.code = @P_PROVIDER_CODE)
          AND (@P_DEVICE_ID IS NULL OR t.deviceId = @P_DEVICE_ID)
          AND (@P_CUSTOMER_PHONE IS NULL OR t.customerPhone = @P_CUSTOMER_PHONE)
          AND (@P_FROM IS NULL OR t.createdAt >= @P_FROM)
          AND (@P_TO IS NULL OR t.createdAt < @P_TO)
        OPTION (RECOMPILE);

        SELECT v.*
        FROM (
            SELECT id, createdAt, amount
            FROM @matching
            ORDER BY CASE WHEN @P_SORT = 'createdAt,ASC' THEN createdAt END ASC,
                     CASE WHEN @P_SORT = 'amount,ASC' THEN amount END ASC,
                     CASE WHEN @P_SORT = 'amount,DESC' THEN amount END DESC,
                     createdAt DESC,
                     id DESC
            OFFSET @P_OFFSET ROWS FETCH NEXT @P_SIZE ROWS ONLY
        ) AS page
        JOIN sny.transactionView v ON v.id = page.id
        ORDER BY CASE WHEN @P_SORT = 'createdAt,ASC' THEN page.createdAt END ASC,
                 CASE WHEN @P_SORT = 'amount,ASC' THEN page.amount END ASC,
                 CASE WHEN @P_SORT = 'amount,DESC' THEN page.amount END DESC,
                 page.createdAt DESC,
                 page.id DESC;

        SELECT COUNT_BIG(*) FROM @matching;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-ADM.36: RS1 the transaction (sny.transactionView columns; empty when unknown), RS2 the steps of every attempt with
-- the code of the template that read each screen, RS3 its callbacks, RS4 the provider messages that settled it
-- (sny.inboundMessageView columns).
CREATE OR ALTER PROCEDURE sny.GET_TRANSACTION_DETAIL
    @P_TRANSACTION_ID   BIGINT,
    @O_STATUS_CODE      NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE   NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        SELECT v.* FROM sny.transactionView v WHERE v.id = @P_TRANSACTION_ID;

        SELECT s.attemptNumber, s.stepNumber, s.stepTypeCode, s.inputValue, s.isCommitStep, s.stepStatusCode,
               s.stepOutcomeCode, s.screenText, mt.code AS matchedTemplateCode, s.screenVerdictCode,
               s.deviceReportedAt
        FROM sny.transactionStep s
        LEFT JOIN sny.messageTemplate mt ON mt.id = s.messageTemplateId
        WHERE s.gatewayTransactionId = @P_TRANSACTION_ID
        ORDER BY s.attemptNumber, s.stepNumber;

        SELECT c.id, c.gatewayTransactionId, t.transactionReference, cl.code AS clientCode, c.eventId,
               c.transactionStatusCode, c.callbackStatusCode, c.attemptCount, c.nextAttemptAt, c.lastHttpStatus,
               c.lastError, c.deliveredAt, c.createdAt
        FROM sny.callbackDelivery c
        JOIN sny.gatewayTransaction t ON t.id = c.gatewayTransactionId
        JOIN sny.client cl ON cl.id = c.clientId
        WHERE c.gatewayTransactionId = @P_TRANSACTION_ID
        ORDER BY c.id;

        SELECT v.*
        FROM sny.inboundMessageView v
        WHERE v.gatewayTransactionId = @P_TRANSACTION_ID
        ORDER BY v.id;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-ADM.37: an operator settles a pay-out in MANUAL_REVIEW as COMPLETED or FAILED (OPERATOR_DECISION).
-- '404' unknown; 'NOT_MANUAL_REVIEW' with @O_TRANSACTION_STATUS; 'STALE' with @O_CURRENT_ROW_VERSION. Two operators
-- at once: the row lock lets one decide; the other then finds it final. RS1 the callback of the final state.
CREATE OR ALTER PROCEDURE sny.RESOLVE_TRANSACTION
    @P_TRANSACTION_ID         BIGINT,
    @P_RESOLUTION             VARCHAR(33),
    @P_PROVIDER_REFERENCE     NVARCHAR(101),
    @P_ROW_VERSION            INT,
    @P_RESOLVED_BY            NVARCHAR(129),
    @P_RESOLUTION_NOTE        NVARCHAR(1001),
    @P_TRACE_ID               VARCHAR(65),
    @O_REASON                 VARCHAR(32)   = NULL OUTPUT,
    @O_TRANSACTION_STATUS     VARCHAR(32)   = NULL OUTPUT,
    @O_CURRENT_ROW_VERSION    INT           = NULL OUTPUT,
    @O_STATUS_CODE            NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE         NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    IF @@TRANCOUNT = 0 AND (@@OPTIONS & 2) = 0
    BEGIN
        SET @O_STATUS_CODE = '400';
        SET @O_STATUS_MESSAGE = 'RESOLVE_TRANSACTION runs inside the caller''s transaction (callback bodies are stored in it)';
        RETURN;
    END;
    BEGIN TRY
        IF @P_RESOLUTION NOT IN ('COMPLETED', 'FAILED')
        BEGIN
            SET @O_STATUS_CODE = '400';
            SET @O_STATUS_MESSAGE = 'A resolution is COMPLETED or FAILED';
            RETURN;
        END;

        SET @O_REASON = NULL;
        SET @O_TRANSACTION_STATUS = NULL;
        SELECT @O_TRANSACTION_STATUS = transactionStatusCode, @O_CURRENT_ROW_VERSION = rowVersion
        FROM sny.gatewayTransaction WITH (UPDLOCK, ROWLOCK)
        WHERE id = @P_TRANSACTION_ID;

        IF @O_TRANSACTION_STATUS IS NULL
        BEGIN
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Transaction ', @P_TRANSACTION_ID, ' does not exist');
            RETURN;
        END;
        IF @O_TRANSACTION_STATUS <> 'MANUAL_REVIEW'
        BEGIN
            SET @O_REASON = 'NOT_MANUAL_REVIEW';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'This transaction is not waiting for a manual decision';
            RETURN;
        END;
        IF @O_CURRENT_ROW_VERSION <> @P_ROW_VERSION
        BEGIN
            SET @O_REASON = 'STALE';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'Changed by someone else';
            RETURN;
        END;

        DECLARE @now DATETIME2(3) = SYSUTCDATETIME();
        UPDATE sny.gatewayTransaction
        SET transactionStatusCode = @P_RESOLUTION,
            failureReasonCode = CASE WHEN @P_RESOLUTION = 'FAILED' THEN 'OPERATOR_DECISION' END,
            failureDetail = CASE WHEN @P_RESOLUTION = 'FAILED' THEN failureDetail END,
            providerReference = COALESCE(@P_PROVIDER_REFERENCE, providerReference),
            resolvedBy = @P_RESOLVED_BY,
            resolutionNote = @P_RESOLUTION_NOTE,
            completedAt = @now,
            updatedAt = @now,
            rowVersion = rowVersion + 1
        WHERE id = @P_TRANSACTION_ID
          AND transactionStatusCode = 'MANUAL_REVIEW'
          AND rowVersion = @P_ROW_VERSION;

        SET @O_TRANSACTION_STATUS = @P_RESOLUTION;
        SET @O_CURRENT_ROW_VERSION = @P_ROW_VERSION + 1;

        DECLARE @final sny.ID_TVP;
        INSERT INTO @final (id) VALUES (@P_TRANSACTION_ID);
        DECLARE @queueStatus NVARCHAR(20), @queueMessage NVARCHAR(500);
        EXEC sny.QUEUE_CALLBACKS @P_TRANSACTION_IDS = @final, @P_TRACE_ID = @P_TRACE_ID,
             @O_STATUS_CODE = @queueStatus OUTPUT, @O_STATUS_MESSAGE = @queueMessage OUTPUT;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        THROW;
    END CATCH
END
GO

-- TransactionExpiryJob: up to @P_BATCH_SIZE QUEUED pay-outs and name checks (NOT_CLAIMED) and
-- AWAITING_PAYMENT pay-ins (NOT_PAID) past expiresAt become EXPIRED, with their callbacks; a payment arriving later is
-- UNMATCHED (review queue). Up to @P_BATCH_SIZE pay-outs that waited in AWAITING_CONFIRMATION longer
-- than @P_CONFIRMATION_TIMEOUT_MINUTES since their result screen (lastDeviceActivityAt) go to MANUAL_REVIEW
-- (CONFIRMATION_TIMEOUT, no callback: not final). MANUAL_REVIEW never expires. Rows are claimed with UPDLOCK/READPAST,
-- so a phone or another instance holding a row is simply skipped. RS1 the new callbacks.
CREATE OR ALTER PROCEDURE sny.EXPIRE_TRANSACTIONS
    @P_BATCH_SIZE                      INT,
    @P_CONFIRMATION_TIMEOUT_MINUTES    INT,
    @P_TRACE_ID                        VARCHAR(65),
    @O_EXPIRED                         INT           = NULL OUTPUT,
    @O_TIMED_OUT                       INT           = NULL OUTPUT,
    @O_STATUS_CODE                     NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE                  NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    IF @@TRANCOUNT = 0 AND (@@OPTIONS & 2) = 0
    BEGIN
        SET @O_STATUS_CODE = '400';
        SET @O_STATUS_MESSAGE = 'EXPIRE_TRANSACTIONS runs inside the caller''s transaction (callback bodies are stored in it)';
        RETURN;
    END;
    BEGIN TRY
        DECLARE @now DATETIME2(3) = SYSUTCDATETIME();
        DECLARE @expired sny.ID_TVP;

        WITH due AS (
            SELECT TOP (@P_BATCH_SIZE) id, transactionTypeCode, transactionStatusCode, failureReasonCode, completedAt,
                   updatedAt, rowVersion
            FROM sny.gatewayTransaction WITH (UPDLOCK, READPAST, ROWLOCK)
            WHERE transactionStatusCode IN ('QUEUED', 'AWAITING_PAYMENT')
              AND expiresAt <= @now
            ORDER BY expiresAt, id
        )
        UPDATE due
        SET transactionStatusCode = 'EXPIRED',
            failureReasonCode = CASE WHEN transactionTypeCode = 'PAYIN' THEN 'NOT_PAID' ELSE 'NOT_CLAIMED' END,
            completedAt = @now,
            updatedAt = @now,
            rowVersion = rowVersion + 1
        OUTPUT inserted.id INTO @expired (id);
        SET @O_EXPIRED = (SELECT COUNT(*) FROM @expired);

        DECLARE @confirmationSince DATETIME2(3) = DATEADD(MINUTE, -@P_CONFIRMATION_TIMEOUT_MINUTES, @now);
        WITH waiting AS (
            SELECT TOP (@P_BATCH_SIZE) id, transactionStatusCode, failureReasonCode, failureDetail, updatedAt,
                   rowVersion
            FROM sny.gatewayTransaction WITH (UPDLOCK, READPAST, ROWLOCK)
            WHERE transactionStatusCode = 'AWAITING_CONFIRMATION'
              AND lastDeviceActivityAt <= @confirmationSince
            ORDER BY id
        )
        UPDATE waiting
        SET transactionStatusCode = 'MANUAL_REVIEW',
            failureReasonCode = 'CONFIRMATION_TIMEOUT',
            failureDetail = CONCAT('No confirmation SMS within ', @P_CONFIRMATION_TIMEOUT_MINUTES, ' minutes'),
            updatedAt = @now,
            rowVersion = rowVersion + 1;
        SET @O_TIMED_OUT = @@ROWCOUNT;

        DECLARE @queueStatus NVARCHAR(20), @queueMessage NVARCHAR(500);
        EXEC sny.QUEUE_CALLBACKS @P_TRANSACTION_IDS = @expired, @P_TRACE_ID = @P_TRACE_ID,
             @O_STATUS_CODE = @queueStatus OUTPUT, @O_STATUS_MESSAGE = @queueMessage OUTPUT;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        THROW;
    END CATCH
END
GO

-- TransactionExpiryJob, silent phones: up to @P_BATCH_SIZE IN_PROGRESS jobs whose last step result (or claim)
-- is older than @P_SILENT_SECONDS end by sny.JOB_END_STATE as a retryable end without a provider answer, reason
-- DEVICE_SILENT: queued again before the commit step was handed out (or failed on the last attempt), MANUAL_REVIEW
-- after. A step result arriving later is refused (KPU-4402). RS1 the new callbacks; @O_ROWS the jobs ended.
CREATE OR ALTER PROCEDURE sny.END_SILENT_JOBS
    @P_SILENT_SECONDS   INT,
    @P_BATCH_SIZE       INT,
    @P_TRACE_ID         VARCHAR(65),
    @O_ROWS             INT           = NULL OUTPUT,
    @O_STATUS_CODE      NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE   NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    IF @@TRANCOUNT = 0 AND (@@OPTIONS & 2) = 0
    BEGIN
        SET @O_STATUS_CODE = '400';
        SET @O_STATUS_MESSAGE = 'END_SILENT_JOBS runs inside the caller''s transaction (callback bodies are stored in it)';
        RETURN;
    END;
    BEGIN TRY
        DECLARE @now DATETIME2(3) = SYSUTCDATETIME();
        DECLARE @silentSince DATETIME2(3) = DATEADD(SECOND, -@P_SILENT_SECONDS, @now);
        DECLARE @silent TABLE (id BIGINT PRIMARY KEY);
        DECLARE @ended TABLE (id BIGINT PRIMARY KEY, attemptNumber INT);

        INSERT INTO @silent (id)
        SELECT TOP (@P_BATCH_SIZE) id
        FROM sny.gatewayTransaction WITH (UPDLOCK, READPAST, ROWLOCK)
        WHERE transactionStatusCode = 'IN_PROGRESS'
          AND COALESCE(lastDeviceActivityAt, claimedAt) < @silentSince
        ORDER BY id;

        UPDATE t
        SET transactionStatusCode = decision.endState,
            failureReasonCode = decision.failureReasonCode,
            failureDetail = CASE WHEN decision.endState = 'QUEUED' THEN NULL
                                 ELSE CONCAT('No step result for more than ', @P_SILENT_SECONDS, ' seconds') END,
            completedAt = CASE WHEN decision.endState = 'FAILED' THEN @now END,
            updatedAt = @now,
            rowVersion = t.rowVersion + 1
        OUTPUT inserted.id, inserted.attemptCount INTO @ended (id, attemptNumber)
        FROM sny.gatewayTransaction t
        JOIN @silent s ON s.id = t.id
        CROSS APPLY sny.JOB_END_STATE(t.transactionTypeCode, t.commitHandedAt, t.attemptCount, t.maxAttempts, 1, 0,
                                      'DEVICE_SILENT') AS decision
        WHERE t.transactionStatusCode = 'IN_PROGRESS';
        SET @O_ROWS = @@ROWCOUNT;

        UPDATE step
        SET stepStatusCode = 'SKIPPED',
            updatedAt = @now
        FROM sny.transactionStep step
        JOIN @ended e ON e.id = step.gatewayTransactionId AND e.attemptNumber = step.attemptNumber
        WHERE step.stepStatusCode = 'PENDING';

        DECLARE @final sny.ID_TVP;
        INSERT INTO @final (id) SELECT id FROM @ended;
        DECLARE @queueStatus NVARCHAR(20), @queueMessage NVARCHAR(500);
        EXEC sny.QUEUE_CALLBACKS @P_TRANSACTION_IDS = @final, @P_TRACE_ID = @P_TRACE_ID,
             @O_STATUS_CODE = @queueStatus OUTPUT, @O_STATUS_MESSAGE = @queueMessage OUTPUT;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        THROW;
    END CATCH
END
GO

-- U-CLI.07 / U-ADM.46: cancels a pay-in that waits for its payment (client and operator) or a pay-out or name
-- check still QUEUED (operator only, @P_IS_OPERATOR = 1), with its callback. The client names its pay-in by reference
-- (@P_CLIENT_ID: only its own pay-ins); the operator by id, with the rowVersion it saw. A cancelled row answers again
-- without a change. '404' unknown; 'NOT_CANCELLABLE' with @O_TRANSACTION_STATUS; 'STALE' with @O_CURRENT_ROW_VERSION
-- (checked after the status, as RESOLVE_TRANSACTION). RS1 the callback of the final state.
CREATE OR ALTER PROCEDURE sny.CANCEL_TRANSACTION
    @P_TRANSACTION_ID         BIGINT,
    @P_TRANSACTION_REFERENCE  VARCHAR(21),
    @P_CLIENT_ID              BIGINT,
    @P_IS_OPERATOR            BIT,
    @P_ROW_VERSION            INT,
    @P_CANCELLED_BY           NVARCHAR(129),
    @P_REASON                 NVARCHAR(1001),
    @P_TRACE_ID               VARCHAR(65),
    @O_TRANSACTION_ID         BIGINT        = NULL OUTPUT,
    @O_REASON                 VARCHAR(32)   = NULL OUTPUT,
    @O_TRANSACTION_STATUS     VARCHAR(32)   = NULL OUTPUT,
    @O_CURRENT_ROW_VERSION    INT           = NULL OUTPUT,
    @O_STATUS_CODE            NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE         NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    IF @@TRANCOUNT = 0 AND (@@OPTIONS & 2) = 0
    BEGIN
        SET @O_STATUS_CODE = '400';
        SET @O_STATUS_MESSAGE = 'CANCEL_TRANSACTION runs inside the caller''s transaction (callback bodies are stored in it)';
        RETURN;
    END;
    BEGIN TRY
        SET @O_TRANSACTION_ID = NULL;
        SET @O_REASON = NULL;
        SET @O_TRANSACTION_STATUS = NULL;
        DECLARE @type VARCHAR(32);
        SELECT @O_TRANSACTION_ID = id, @type = transactionTypeCode, @O_TRANSACTION_STATUS = transactionStatusCode,
               @O_CURRENT_ROW_VERSION = rowVersion
        FROM sny.gatewayTransaction WITH (UPDLOCK, ROWLOCK)
        WHERE (@P_TRANSACTION_ID IS NULL OR id = @P_TRANSACTION_ID)
          AND (@P_TRANSACTION_REFERENCE IS NULL OR transactionReference = @P_TRANSACTION_REFERENCE)
          AND (@P_TRANSACTION_ID IS NOT NULL OR @P_TRANSACTION_REFERENCE IS NOT NULL)
          AND (@P_CLIENT_ID IS NULL OR (clientId = @P_CLIENT_ID AND transactionTypeCode = 'PAYIN'))
        OPTION (RECOMPILE);

        IF @O_TRANSACTION_ID IS NULL
        BEGIN
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = 'Transaction not found';
            RETURN;
        END;
        IF @O_TRANSACTION_STATUS = 'CANCELLED'
        BEGIN
            SET @O_STATUS_CODE = '200';
            SET @O_STATUS_MESSAGE = 'OK';
            RETURN;
        END;
        IF NOT (@O_TRANSACTION_STATUS = 'AWAITING_PAYMENT'
                OR (@P_IS_OPERATOR = 1 AND @O_TRANSACTION_STATUS = 'QUEUED'))
        BEGIN
            SET @O_REASON = 'NOT_CANCELLABLE';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'This transaction can no longer be cancelled';
            RETURN;
        END;
        IF @P_IS_OPERATOR = 1 AND @O_CURRENT_ROW_VERSION <> @P_ROW_VERSION
        BEGIN
            SET @O_REASON = 'STALE';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'Changed by someone else';
            RETURN;
        END;

        DECLARE @now DATETIME2(3) = SYSUTCDATETIME();
        UPDATE sny.gatewayTransaction
        SET transactionStatusCode = 'CANCELLED',
            failureReasonCode = 'CANCELLED',
            completedAt = @now,
            resolvedBy = CASE WHEN @P_IS_OPERATOR = 1 THEN @P_CANCELLED_BY END,
            resolutionNote = CASE WHEN @P_IS_OPERATOR = 1 THEN @P_REASON END,
            updatedAt = @now,
            rowVersion = rowVersion + 1
        WHERE id = @O_TRANSACTION_ID
          AND transactionStatusCode IN ('AWAITING_PAYMENT', 'QUEUED');

        SET @O_TRANSACTION_STATUS = 'CANCELLED';
        SET @O_CURRENT_ROW_VERSION = @O_CURRENT_ROW_VERSION + 1;

        DECLARE @final sny.ID_TVP;
        INSERT INTO @final (id) VALUES (@O_TRANSACTION_ID);
        DECLARE @queueStatus NVARCHAR(20), @queueMessage NVARCHAR(500);
        EXEC sny.QUEUE_CALLBACKS @P_TRANSACTION_IDS = @final, @P_TRACE_ID = @P_TRACE_ID,
             @O_STATUS_CODE = @queueStatus OUTPUT, @O_STATUS_MESSAGE = @queueMessage OUTPUT;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        THROW;
    END CATCH
END
GO

-- The provider's "received" SMS settles a pay-in, inside the caller's transaction:
-- AWAITING_PAYMENT → COMPLETED with the receipt number and the callback; with @P_IS_EXPIRED_ALLOWED = 1 (an operator's
-- attach) also EXPIRED → COMPLETED. The move is conditional on the status, so of two messages for one pay-in only
-- one completes it. @P_RESOLVED_BY / @P_RESOLUTION_NOTE are the operator and reason of an attach (null for a match).
-- 'NOT_OPEN' with @O_TRANSACTION_STATUS for any other state or type; '404' unknown. Called by PROCESS_INBOUND_MESSAGE
-- and ATTACH_MESSAGE. RS1 the callback.
CREATE OR ALTER PROCEDURE sny.COMPLETE_PAYIN_BY_MESSAGE
    @P_TRANSACTION_ID         BIGINT,
    @P_PROVIDER_REFERENCE     NVARCHAR(101),
    @P_IS_EXPIRED_ALLOWED     BIT,
    @P_RESOLVED_BY            NVARCHAR(129),
    @P_RESOLUTION_NOTE        NVARCHAR(1001),
    @P_TRACE_ID               VARCHAR(65),
    @O_REASON                 VARCHAR(32)   = NULL OUTPUT,
    @O_TRANSACTION_STATUS     VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE            NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE         NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    IF @@TRANCOUNT = 0 AND (@@OPTIONS & 2) = 0
    BEGIN
        SET @O_STATUS_CODE = '400';
        SET @O_STATUS_MESSAGE = 'COMPLETE_PAYIN_BY_MESSAGE runs inside the caller''s transaction';
        RETURN;
    END;
    BEGIN TRY
        SET @O_REASON = NULL;
        SET @O_TRANSACTION_STATUS = NULL;
        DECLARE @type VARCHAR(32);
        SELECT @O_TRANSACTION_STATUS = transactionStatusCode, @type = transactionTypeCode
        FROM sny.gatewayTransaction WITH (UPDLOCK, ROWLOCK)
        WHERE id = @P_TRANSACTION_ID;

        IF @O_TRANSACTION_STATUS IS NULL
        BEGIN
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Transaction ', @P_TRANSACTION_ID, ' does not exist');
            RETURN;
        END;
        IF @type <> 'PAYIN'
           OR NOT (@O_TRANSACTION_STATUS = 'AWAITING_PAYMENT'
                   OR (@P_IS_EXPIRED_ALLOWED = 1 AND @O_TRANSACTION_STATUS = 'EXPIRED'))
        BEGIN
            SET @O_REASON = 'NOT_OPEN';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'This pay-in cannot be completed by a message';
            RETURN;
        END;

        DECLARE @now DATETIME2(3) = SYSUTCDATETIME();
        UPDATE sny.gatewayTransaction
        SET transactionStatusCode = 'COMPLETED',
            providerReference = COALESCE(@P_PROVIDER_REFERENCE, providerReference),
            failureReasonCode = NULL,
            failureDetail = NULL,
            resolvedBy = COALESCE(@P_RESOLVED_BY, resolvedBy),
            resolutionNote = COALESCE(@P_RESOLUTION_NOTE, resolutionNote),
            completedAt = @now,
            updatedAt = @now,
            rowVersion = rowVersion + 1
        WHERE id = @P_TRANSACTION_ID
          AND transactionTypeCode = 'PAYIN'
          AND transactionStatusCode IN ('AWAITING_PAYMENT', 'EXPIRED');
        SET @O_TRANSACTION_STATUS = 'COMPLETED';

        DECLARE @final sny.ID_TVP;
        INSERT INTO @final (id) VALUES (@P_TRANSACTION_ID);
        DECLARE @queueStatus NVARCHAR(20), @queueMessage NVARCHAR(500);
        EXEC sny.QUEUE_CALLBACKS @P_TRANSACTION_IDS = @final, @P_TRACE_ID = @P_TRACE_ID,
             @O_STATUS_CODE = @queueStatus OUTPUT, @O_STATUS_MESSAGE = @queueMessage OUTPUT;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        THROW;
    END CATCH
END
GO

-- The provider's "sent" SMS settles a pay-out, inside the caller's transaction:
-- IN_PROGRESS, AWAITING_CONFIRMATION or MANUAL_REVIEW → COMPLETED with its receipt number and the callback; the steps
-- the phone has not reported are SKIPPED (its later step result answers KPU-4402 {status: COMPLETED}). A pay-out that
-- waited in MANUAL_REVIEW, or one an operator attached (@P_RESOLUTION_NOTE: the reason), is resolved by
-- @P_RESOLVED_BY. 'NOT_OPEN' with @O_TRANSACTION_STATUS for any other state or type; '404' unknown. Called by
-- PROCESS_INBOUND_MESSAGE and ATTACH_MESSAGE. RS1 the callback.
CREATE OR ALTER PROCEDURE sny.COMPLETE_PAYOUT_BY_MESSAGE
    @P_TRANSACTION_ID         BIGINT,
    @P_PROVIDER_REFERENCE     NVARCHAR(101),
    @P_RESOLVED_BY            NVARCHAR(129),
    @P_RESOLUTION_NOTE        NVARCHAR(1001),
    @P_TRACE_ID               VARCHAR(65),
    @O_REASON                 VARCHAR(32)   = NULL OUTPUT,
    @O_TRANSACTION_STATUS     VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE            NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE         NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    IF @@TRANCOUNT = 0 AND (@@OPTIONS & 2) = 0
    BEGIN
        SET @O_STATUS_CODE = '400';
        SET @O_STATUS_MESSAGE = 'COMPLETE_PAYOUT_BY_MESSAGE runs inside the caller''s transaction';
        RETURN;
    END;
    BEGIN TRY
        SET @O_REASON = NULL;
        SET @O_TRANSACTION_STATUS = NULL;
        DECLARE @type VARCHAR(32), @attemptCount INT;
        SELECT @O_TRANSACTION_STATUS = transactionStatusCode, @type = transactionTypeCode,
               @attemptCount = attemptCount
        FROM sny.gatewayTransaction WITH (UPDLOCK, ROWLOCK)
        WHERE id = @P_TRANSACTION_ID;

        IF @O_TRANSACTION_STATUS IS NULL
        BEGIN
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Transaction ', @P_TRANSACTION_ID, ' does not exist');
            RETURN;
        END;
        IF @type <> 'PAYOUT'
           OR @O_TRANSACTION_STATUS NOT IN ('IN_PROGRESS', 'AWAITING_CONFIRMATION', 'MANUAL_REVIEW')
        BEGIN
            SET @O_REASON = 'NOT_OPEN';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'This pay-out cannot be completed by a message';
            RETURN;
        END;

        DECLARE @isDecision BIT = CASE WHEN @O_TRANSACTION_STATUS = 'MANUAL_REVIEW' OR @P_RESOLUTION_NOTE IS NOT NULL
                                       THEN 1 ELSE 0 END;
        DECLARE @now DATETIME2(3) = SYSUTCDATETIME();
        UPDATE sny.gatewayTransaction
        SET transactionStatusCode = 'COMPLETED',
            providerReference = COALESCE(@P_PROVIDER_REFERENCE, providerReference),
            failureReasonCode = NULL,
            failureDetail = NULL,
            resolvedBy = CASE WHEN @isDecision = 1 THEN @P_RESOLVED_BY ELSE resolvedBy END,
            resolutionNote = CASE WHEN @isDecision = 1
                                  THEN COALESCE(@P_RESOLUTION_NOTE, N'Settled by the provider''s SMS')
                                  ELSE resolutionNote END,
            completedAt = @now,
            updatedAt = @now,
            rowVersion = rowVersion + 1
        WHERE id = @P_TRANSACTION_ID
          AND transactionStatusCode IN ('IN_PROGRESS', 'AWAITING_CONFIRMATION', 'MANUAL_REVIEW');

        UPDATE sny.transactionStep
        SET stepStatusCode = 'SKIPPED',
            updatedAt = @now
        WHERE gatewayTransactionId = @P_TRANSACTION_ID
          AND attemptNumber = @attemptCount
          AND stepStatusCode = 'PENDING';
        SET @O_TRANSACTION_STATUS = 'COMPLETED';

        DECLARE @final sny.ID_TVP;
        INSERT INTO @final (id) VALUES (@P_TRANSACTION_ID);
        DECLARE @queueStatus NVARCHAR(20), @queueMessage NVARCHAR(500);
        EXEC sny.QUEUE_CALLBACKS @P_TRANSACTION_IDS = @final, @P_TRACE_ID = @P_TRACE_ID,
             @O_STATUS_CODE = @queueStatus OUTPUT, @O_STATUS_MESSAGE = @queueMessage OUTPUT;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        THROW;
    END CATCH
END
GO

-- U-ADM.40: RS1 one row of counts (all clients, or @P_CLIENT_ID only); RS2 per active provider (linked to the client
-- when one is given) its phones online now for pay-outs and pay-ins and its active phones in all. A phone counts only
-- when the phone and its login are active. messagesInReview counts the UNMATCHED and UNPARSED
-- messages.
CREATE OR ALTER PROCEDURE sny.GET_DASHBOARD
    @P_CLIENT_ID        BIGINT,
    @P_ONLINE_SECONDS   INT,
    @O_STATUS_CODE      NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE   NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        DECLARE @onlineSince DATETIME2(3) = DATEADD(SECOND, -@P_ONLINE_SECONDS, SYSUTCDATETIME());

        SELECT
            (SELECT COUNT(*) FROM sny.gatewayTransaction
             WHERE transactionTypeCode = 'PAYOUT' AND transactionStatusCode = 'QUEUED'
               AND (@P_CLIENT_ID IS NULL OR clientId = @P_CLIENT_ID)) AS queuedPayouts,
            (SELECT COUNT(*) FROM sny.gatewayTransaction
             WHERE transactionStatusCode = 'IN_PROGRESS'
               AND (@P_CLIENT_ID IS NULL OR clientId = @P_CLIENT_ID)) AS runningJobs,
            (SELECT COUNT(*) FROM sny.gatewayTransaction
             WHERE transactionStatusCode = 'AWAITING_CONFIRMATION'
               AND (@P_CLIENT_ID IS NULL OR clientId = @P_CLIENT_ID)) AS awaitingConfirmation,
            (SELECT COUNT(*) FROM sny.gatewayTransaction
             WHERE transactionStatusCode = 'MANUAL_REVIEW'
               AND (@P_CLIENT_ID IS NULL OR clientId = @P_CLIENT_ID)) AS manualReview,
            (SELECT COUNT(*) FROM sny.gatewayTransaction
             WHERE transactionTypeCode = 'PAYIN' AND transactionStatusCode = 'AWAITING_PAYMENT'
               AND (@P_CLIENT_ID IS NULL OR clientId = @P_CLIENT_ID)) AS openPayins,
            (SELECT COUNT(*) FROM sny.inboundMessage
             WHERE messageStatusCode IN ('UNMATCHED', 'UNPARSED')
               AND (@P_CLIENT_ID IS NULL OR clientId = @P_CLIENT_ID)) AS messagesInReview,
            (SELECT COUNT(*) FROM sny.callbackDelivery
             WHERE callbackStatusCode = 'FAILED'
               AND (@P_CLIENT_ID IS NULL OR clientId = @P_CLIENT_ID)) AS failedCallbacks,
            (SELECT COUNT(*) FROM sny.callbackDelivery
             WHERE callbackStatusCode = 'PENDING'
               AND (@P_CLIENT_ID IS NULL OR clientId = @P_CLIENT_ID)) AS pendingCallbacks,
            (SELECT MIN(createdAt) FROM sny.gatewayTransaction
             WHERE transactionStatusCode = 'QUEUED'
               AND (@P_CLIENT_ID IS NULL OR clientId = @P_CLIENT_ID)) AS oldestQueuedAt,
            (SELECT MIN(createdAt) FROM sny.gatewayTransaction
             WHERE transactionStatusCode = 'MANUAL_REVIEW'
               AND (@P_CLIENT_ID IS NULL OR clientId = @P_CLIENT_ID)) AS oldestManualReviewAt
        OPTION (RECOMPILE);

        SELECT p.code AS providerCode,
               (SELECT COUNT(*)
                FROM sny.device d
                JOIN sny.gatewayUser u ON u.id = d.gatewayUserId
                WHERE d.ussdProviderId = p.id AND d.canExecutePayout = 1 AND d.isActive = 1 AND u.isActive = 1
                  AND d.lastSeenAt >= @onlineSince
                  AND (@P_CLIENT_ID IS NULL OR d.clientId = @P_CLIENT_ID)) AS payoutPhonesOnline,
               (SELECT COUNT(*)
                FROM sny.device d
                JOIN sny.gatewayUser u ON u.id = d.gatewayUserId
                JOIN sny.devicePayinProvider dp ON dp.deviceId = d.id
                WHERE dp.providerId = p.id AND dp.isActive = 1 AND d.isActive = 1 AND u.isActive = 1
                  AND d.lastSeenAt >= @onlineSince
                  AND (@P_CLIENT_ID IS NULL OR d.clientId = @P_CLIENT_ID)) AS payinPhonesOnline,
               (SELECT COUNT(*)
                FROM sny.device d
                JOIN sny.gatewayUser u ON u.id = d.gatewayUserId
                WHERE d.isActive = 1 AND u.isActive = 1
                  AND (@P_CLIENT_ID IS NULL OR d.clientId = @P_CLIENT_ID)
                  AND (d.ussdProviderId = p.id
                       OR EXISTS (SELECT 1 FROM sny.devicePayinProvider dp
                                  WHERE dp.deviceId = d.id AND dp.providerId = p.id AND dp.isActive = 1))) AS phonesTotal
        FROM sny.provider p
        WHERE p.isActive = 1
          AND (@P_CLIENT_ID IS NULL
               OR EXISTS (SELECT 1 FROM sny.clientProvider cp WHERE cp.clientId = @P_CLIENT_ID AND cp.providerId = p.id))
        ORDER BY p.code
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
