-- ============================================================================================================
-- R: gateway procedures of module "callback" (U-ADM.38–39): the outbox
-- of the callbacks a client gets when its transaction becomes final. Called by repo/callback/CallbackRepo and, for
-- QUEUE_CALLBACKS, by every procedure that makes a transaction final. Conventions as R__sny_procedures_client.sql.
-- One callback row per final state (UQ_callbackDelivery_transaction_status), written in the database transaction that
-- made the state final; its body is built once in Java (CallbackPayloadBuilder) inside that same transaction and sent
-- byte for byte on every attempt. CallbackDeliveryJob claims due rows with a lease and records each attempt.
-- ============================================================================================================

-- Writes the callback rows of the transactions in @P_TRANSACTION_IDS that are final and have none for their status
-- yet, and returns them (RS1) with the fields of the body, so the caller's service builds the body and
-- stores it with SET_CALLBACK_PAYLOADS before its transaction commits. @P_TRACE_ID is the trace of the request or job
-- that ended the transactions (the X-Trace-Id header of the callback). Called only by procedures that run inside the
-- caller's transaction.
CREATE OR ALTER PROCEDURE sny.QUEUE_CALLBACKS
    @P_TRANSACTION_IDS  sny.ID_TVP READONLY,
    @P_TRACE_ID         VARCHAR(65),
    @O_STATUS_CODE      NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE   NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        DECLARE @queued TABLE (id BIGINT PRIMARY KEY);

        INSERT INTO sny.callbackDelivery (clientId, gatewayTransactionId, eventId, transactionStatusCode,
                                          callbackStatusCode, nextAttemptAt, traceId)
        OUTPUT inserted.id INTO @queued (id)
        SELECT t.clientId, t.id, LOWER(CONVERT(CHAR(36), NEWID())), t.transactionStatusCode, 'PENDING',
               SYSUTCDATETIME(), @P_TRACE_ID
        FROM @P_TRANSACTION_IDS ids
        JOIN sny.gatewayTransaction t ON t.id = ids.id
        JOIN sny.transactionStatus s ON s.code = t.transactionStatusCode
        WHERE s.isFinal = 1
          AND NOT EXISTS (SELECT 1 FROM sny.callbackDelivery existing
                          WHERE existing.gatewayTransactionId = t.id
                            AND existing.transactionStatusCode = t.transactionStatusCode);

        SELECT c.id AS callbackId, c.eventId, t.transactionReference, t.clientReference, t.transactionTypeCode,
               c.transactionStatusCode, t.amount, t.currencyCode, t.customerPhone, t.providerReference,
               t.recipientName, t.failureReasonCode, t.completedAt
        FROM @queued q
        JOIN sny.callbackDelivery c ON c.id = q.id
        JOIN sny.gatewayTransaction t ON t.id = c.gatewayTransactionId
        ORDER BY c.id;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        THROW;
    END CATCH
END
GO

-- Stores the bodies of callback rows QUEUE_CALLBACKS just wrote (in the same transaction). A body is set once: a row
-- that already has one keeps it (sent unchanged on every attempt). @O_ROWS = bodies stored.
CREATE OR ALTER PROCEDURE sny.SET_CALLBACK_PAYLOADS
    @P_PAYLOADS         sny.CALLBACK_PAYLOAD_TVP READONLY,
    @O_ROWS             INT           = NULL OUTPUT,
    @O_STATUS_CODE      NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE   NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    BEGIN TRY
        UPDATE c
        SET payloadJson = p.payloadJson,
            updatedAt = SYSUTCDATETIME()
        FROM sny.callbackDelivery c
        JOIN @P_PAYLOADS p ON p.callbackId = c.id
        WHERE c.payloadJson IS NULL;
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

-- CallbackDeliveryJob: claims up to @P_BATCH_SIZE due callbacks (PENDING, with a body, nextAttemptAt reached, no live
-- lease) for @P_LEASE_SECONDS, oldest first, in one conditional UPDATE. RS1 the claimed rows with the client's
-- current callback address and encrypted secret (a changed URL applies to the next attempt; the body never changes).
CREATE OR ALTER PROCEDURE sny.CLAIM_DUE_CALLBACKS
    @P_BATCH_SIZE       INT,
    @P_LEASE_SECONDS    INT,
    @P_CLAIMED_BY       VARCHAR(65),
    @O_STATUS_CODE      NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE   NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        DECLARE @now DATETIME2(3) = SYSUTCDATETIME();
        DECLARE @claimed TABLE (id BIGINT PRIMARY KEY);

        WITH due AS (
            SELECT TOP (@P_BATCH_SIZE) id, claimedBy, claimedUntil, updatedAt
            FROM sny.callbackDelivery WITH (UPDLOCK, READPAST, ROWLOCK)
            WHERE callbackStatusCode = 'PENDING'
              AND payloadJson IS NOT NULL
              AND nextAttemptAt <= @now
              AND (claimedUntil IS NULL OR claimedUntil < @now)
            ORDER BY nextAttemptAt, id
        )
        UPDATE due
        SET claimedBy = @P_CLAIMED_BY,
            claimedUntil = DATEADD(SECOND, @P_LEASE_SECONDS, @now),
            updatedAt = @now
        OUTPUT inserted.id INTO @claimed (id);

        SELECT c.id, c.eventId, c.payloadJson, c.attemptCount, c.traceId, c.clientId, cl.callbackUrl,
               cl.callbackSecretEncrypted
        FROM @claimed claimed
        JOIN sny.callbackDelivery c ON c.id = claimed.id
        JOIN sny.client cl ON cl.id = c.clientId
        ORDER BY c.id;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- The result of one claimed callback, decided by CallbackDeliveryJob: DELIVERED (2xx), PENDING (failed, sent again
-- @P_RETRY_DELAY_SECONDS from now), FAILED (failed for the last allowed time) or SKIPPED (the client has no URL or no
-- secret; not an attempt). Only the holder of the lease may write it; @O_ROWS = 0 when the lease was lost.
CREATE OR ALTER PROCEDURE sny.RECORD_CALLBACK_RESULT
    @P_CALLBACK_ID           BIGINT,
    @P_CLAIMED_BY            VARCHAR(65),
    @P_CALLBACK_STATUS_CODE  VARCHAR(33),
    @P_HTTP_STATUS           INT,
    @P_ERROR                 NVARCHAR(501),
    @P_RETRY_DELAY_SECONDS   INT,
    @O_ROWS                  INT           = NULL OUTPUT,
    @O_STATUS_CODE           NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE        NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        IF @P_CALLBACK_STATUS_CODE NOT IN ('DELIVERED', 'PENDING', 'FAILED', 'SKIPPED')
        BEGIN
            SET @O_STATUS_CODE = '400';
            SET @O_STATUS_MESSAGE = CONCAT('Unknown callback result ', @P_CALLBACK_STATUS_CODE);
            RETURN;
        END;
        DECLARE @now DATETIME2(3) = SYSUTCDATETIME();

        UPDATE sny.callbackDelivery
        SET callbackStatusCode = @P_CALLBACK_STATUS_CODE,
            attemptCount = attemptCount + CASE WHEN @P_CALLBACK_STATUS_CODE = 'SKIPPED' THEN 0 ELSE 1 END,
            nextAttemptAt = CASE WHEN @P_CALLBACK_STATUS_CODE = 'PENDING'
                                 THEN DATEADD(SECOND, @P_RETRY_DELAY_SECONDS, @now) END,
            lastHttpStatus = @P_HTTP_STATUS,
            lastError = @P_ERROR,
            deliveredAt = CASE WHEN @P_CALLBACK_STATUS_CODE = 'DELIVERED' THEN @now END,
            claimedBy = NULL,
            claimedUntil = NULL,
            updatedAt = @now
        WHERE id = @P_CALLBACK_ID
          AND claimedBy = CAST(@P_CLAIMED_BY AS VARCHAR(64))
          AND callbackStatusCode = 'PENDING';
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

-- U-ADM.38: one page of callbacks, newest first. Every filter is optional (from inclusive, to exclusive). RS1 the page,
-- RS2 the total.
CREATE OR ALTER PROCEDURE sny.SEARCH_CALLBACKS
    @P_CLIENT_ID             BIGINT,
    @P_CALLBACK_STATUS_CODE  VARCHAR(32),
    @P_TRANSACTION_ID        BIGINT,
    @P_FROM                  DATETIME2(3),
    @P_TO                    DATETIME2(3),
    @P_OFFSET                INT,
    @P_SIZE                  INT,
    @O_STATUS_CODE           NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE        NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        SELECT c.id, c.gatewayTransactionId, t.transactionReference, cl.code AS clientCode, c.eventId,
               c.transactionStatusCode, c.callbackStatusCode, c.attemptCount, c.nextAttemptAt, c.lastHttpStatus,
               c.lastError, c.deliveredAt, c.createdAt
        FROM sny.callbackDelivery c
        JOIN sny.gatewayTransaction t ON t.id = c.gatewayTransactionId
        JOIN sny.client cl ON cl.id = c.clientId
        WHERE (@P_CLIENT_ID IS NULL OR c.clientId = @P_CLIENT_ID)
          AND (@P_CALLBACK_STATUS_CODE IS NULL OR c.callbackStatusCode = CAST(@P_CALLBACK_STATUS_CODE AS VARCHAR(32)))
          AND (@P_TRANSACTION_ID IS NULL OR c.gatewayTransactionId = @P_TRANSACTION_ID)
          AND (@P_FROM IS NULL OR c.createdAt >= @P_FROM)
          AND (@P_TO IS NULL OR c.createdAt < @P_TO)
        ORDER BY c.createdAt DESC, c.id DESC
        OFFSET @P_OFFSET ROWS FETCH NEXT @P_SIZE ROWS ONLY
        OPTION (RECOMPILE);

        SELECT COUNT_BIG(*)
        FROM sny.callbackDelivery c
        WHERE (@P_CLIENT_ID IS NULL OR c.clientId = @P_CLIENT_ID)
          AND (@P_CALLBACK_STATUS_CODE IS NULL OR c.callbackStatusCode = CAST(@P_CALLBACK_STATUS_CODE AS VARCHAR(32)))
          AND (@P_TRANSACTION_ID IS NULL OR c.gatewayTransactionId = @P_TRANSACTION_ID)
          AND (@P_FROM IS NULL OR c.createdAt >= @P_FROM)
          AND (@P_TO IS NULL OR c.createdAt < @P_TO)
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

-- One callback in the shape of U-ADM.38 (RS1; empty when it does not exist).
CREATE OR ALTER PROCEDURE sny.GET_CALLBACK
    @P_CALLBACK_ID      BIGINT,
    @O_STATUS_CODE      NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE   NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        SELECT c.id, c.gatewayTransactionId, t.transactionReference, cl.code AS clientCode, c.eventId,
               c.transactionStatusCode, c.callbackStatusCode, c.attemptCount, c.nextAttemptAt, c.lastHttpStatus,
               c.lastError, c.deliveredAt, c.createdAt
        FROM sny.callbackDelivery c
        JOIN sny.gatewayTransaction t ON t.id = c.gatewayTransactionId
        JOIN sny.client cl ON cl.id = c.clientId
        WHERE c.id = @P_CALLBACK_ID;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-ADM.39: a FAILED callback is PENDING again and due now; its attempts are kept, so a further failure fails it again
-- at once (one more try per operator decision). '404' when unknown; 'NOT_FAILED' with @O_CALLBACK_STATUS otherwise.
CREATE OR ALTER PROCEDURE sny.RETRY_CALLBACK
    @P_CALLBACK_ID         BIGINT,
    @O_CALLBACK_STATUS     VARCHAR(32)   = NULL OUTPUT,
    @O_REASON              VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE         NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE      NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    BEGIN TRY
        SET @O_CALLBACK_STATUS = NULL;
        SET @O_REASON = NULL;
        UPDATE sny.callbackDelivery
        SET callbackStatusCode = 'PENDING',
            nextAttemptAt = SYSUTCDATETIME(),
            claimedBy = NULL,
            claimedUntil = NULL,
            updatedAt = SYSUTCDATETIME()
        WHERE id = @P_CALLBACK_ID
          AND callbackStatusCode = 'FAILED';

        IF @@ROWCOUNT = 1
        BEGIN
            SET @O_CALLBACK_STATUS = 'PENDING';
            SET @O_STATUS_CODE = '200';
            SET @O_STATUS_MESSAGE = 'OK';
            RETURN;
        END;

        SELECT @O_CALLBACK_STATUS = callbackStatusCode FROM sny.callbackDelivery WHERE id = @P_CALLBACK_ID;
        IF @O_CALLBACK_STATUS IS NULL
        BEGIN
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Callback ', @P_CALLBACK_ID, ' does not exist');
            RETURN;
        END;
        SET @O_REASON = 'NOT_FAILED';
        SET @O_STATUS_CODE = '409';
        SET @O_STATUS_MESSAGE = 'Only a failed callback can be sent again';
    END TRY
    BEGIN CATCH
        IF @callerTransaction = 1
            THROW;
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO
