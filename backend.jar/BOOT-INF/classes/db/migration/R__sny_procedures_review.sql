-- ============================================================================================================
-- R: gateway procedures of module "review" (U-ADM.43–45): an operator
-- attaches a message that could not be placed to the transaction it settles, dismisses it with a note, or puts the
-- messages of the review queue back for processing after a template change. Called by repo/message/ReviewRepo.
-- Conventions as R__sny_procedures_client.sql. Attach completes the transaction through the same procedures as an
-- automatic match (COMPLETE_PAYIN_BY_MESSAGE, COMPLETE_PAYOUT_BY_MESSAGE in R__sny_procedures_transaction.sql).
-- ============================================================================================================

-- U-ADM.43, inside the caller's transaction: message @P_MESSAGE_ID (UNMATCHED or UNPARSED, else
-- 'NOT_IN_REVIEW' with @O_MESSAGE_STATUS) settles transaction @P_TRANSACTION_ID as an automatic match would. Refusals in
-- @O_REASON, checked in this order: 'OTHER_CLIENT', 'OTHER_PROVIDER', 'TYPE_MISMATCH' (PAYIN_RECEIVED fits a pay-in,
-- PAYOUT_SENT a pay-out; an UNPARSED message fits either, a name check nothing), 'NOT_OPEN' (pay-in AWAITING_PAYMENT
-- or EXPIRED, pay-out AWAITING_CONFIRMATION or MANUAL_REVIEW; @O_TRANSACTION_STATUS), 'AMOUNT_DIFFERS' (unless
-- @P_IS_AMOUNT_MISMATCH_ACCEPTED), 'RECEIPT_USED' (its provider receipt already settled another transaction). '404'
-- with 'MESSAGE_NOT_FOUND' or 'TRANSACTION_NOT_FOUND'. Two operators attaching to one transaction at once: the row lock
-- lets one complete it; the other then finds it final ('NOT_OPEN'). RS1 the callback.
CREATE OR ALTER PROCEDURE sny.ATTACH_MESSAGE
    @P_MESSAGE_ID                    BIGINT,
    @P_TRANSACTION_ID                BIGINT,
    @P_IS_AMOUNT_MISMATCH_ACCEPTED   BIT,
    @P_ATTACHED_BY                   NVARCHAR(129),
    @P_REASON                        NVARCHAR(1001),
    @P_TRACE_ID                      VARCHAR(65),
    @O_REASON                        VARCHAR(32)   = NULL OUTPUT,
    @O_MESSAGE_STATUS                VARCHAR(32)   = NULL OUTPUT,
    @O_TRANSACTION_STATUS            VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE                   NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE                NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    IF @@TRANCOUNT = 0 AND (@@OPTIONS & 2) = 0
    BEGIN
        SET @O_STATUS_CODE = '400';
        SET @O_STATUS_MESSAGE = 'ATTACH_MESSAGE runs inside the caller''s transaction (callback bodies are stored in it)';
        RETURN;
    END;
    BEGIN TRY
        SET @O_REASON = NULL;
        SET @O_MESSAGE_STATUS = NULL;
        SET @O_TRANSACTION_STATUS = NULL;
        DECLARE @messageClientId BIGINT, @messageProviderId BIGINT, @messageType VARCHAR(32), @messageAmount DECIMAL(28,8),
                @messageReference NVARCHAR(100);
        SELECT @O_MESSAGE_STATUS = messageStatusCode, @messageClientId = clientId, @messageProviderId = providerId,
               @messageType = messageTypeCode, @messageAmount = parsedAmount,
               @messageReference = parsedProviderReference
        FROM sny.inboundMessage WITH (UPDLOCK, ROWLOCK)
        WHERE id = @P_MESSAGE_ID;

        IF @O_MESSAGE_STATUS IS NULL
        BEGIN
            SET @O_REASON = 'MESSAGE_NOT_FOUND';
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = 'Message not found';
            RETURN;
        END;
        IF @O_MESSAGE_STATUS NOT IN ('UNMATCHED', 'UNPARSED')
        BEGIN
            SET @O_REASON = 'NOT_IN_REVIEW';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'This message is not waiting for review';
            RETURN;
        END;

        DECLARE @clientId BIGINT, @providerId BIGINT, @type VARCHAR(32), @amount DECIMAL(28,8);
        SELECT @O_TRANSACTION_STATUS = transactionStatusCode, @clientId = clientId, @providerId = providerId,
               @type = transactionTypeCode, @amount = amount
        FROM sny.gatewayTransaction WITH (UPDLOCK, ROWLOCK)
        WHERE id = @P_TRANSACTION_ID;

        IF @O_TRANSACTION_STATUS IS NULL
            SET @O_REASON = 'TRANSACTION_NOT_FOUND';
        ELSE IF @clientId <> @messageClientId
            SET @O_REASON = 'OTHER_CLIENT';
        ELSE IF @providerId <> @messageProviderId
            SET @O_REASON = 'OTHER_PROVIDER';
        ELSE IF @type NOT IN ('PAYIN', 'PAYOUT')
             OR (@messageType = 'PAYIN_RECEIVED' AND @type <> 'PAYIN')
             OR (@messageType = 'PAYOUT_SENT' AND @type <> 'PAYOUT')
             OR @messageType = 'IGNORED'
            SET @O_REASON = 'TYPE_MISMATCH';
        ELSE IF NOT ((@type = 'PAYIN' AND @O_TRANSACTION_STATUS IN ('AWAITING_PAYMENT', 'EXPIRED'))
                     OR (@type = 'PAYOUT' AND @O_TRANSACTION_STATUS IN ('AWAITING_CONFIRMATION', 'MANUAL_REVIEW')))
            SET @O_REASON = 'NOT_OPEN';
        ELSE IF @messageAmount IS NOT NULL AND @messageAmount <> @amount AND @P_IS_AMOUNT_MISMATCH_ACCEPTED = 0
            SET @O_REASON = 'AMOUNT_DIFFERS';
        ELSE IF @messageReference IS NOT NULL
                AND EXISTS (SELECT 1 FROM sny.gatewayTransaction other
                            WHERE other.providerId = @providerId
                              AND other.transactionTypeCode = @type
                              AND other.providerReference = @messageReference
                              AND other.id <> @P_TRANSACTION_ID)
            SET @O_REASON = 'RECEIPT_USED';

        IF @O_REASON IS NOT NULL
        BEGIN
            SET @O_STATUS_CODE = CASE WHEN @O_REASON = 'TRANSACTION_NOT_FOUND' THEN '404' ELSE '400' END;
            SET @O_STATUS_MESSAGE = 'This message cannot settle that transaction';
            RETURN;
        END;

        DECLARE @completeReason VARCHAR(32), @completeStatus VARCHAR(32);
        IF @type = 'PAYIN'
            EXEC sny.COMPLETE_PAYIN_BY_MESSAGE @P_TRANSACTION_ID = @P_TRANSACTION_ID,
                 @P_PROVIDER_REFERENCE = @messageReference, @P_IS_EXPIRED_ALLOWED = 1,
                 @P_RESOLVED_BY = @P_ATTACHED_BY, @P_RESOLUTION_NOTE = @P_REASON, @P_TRACE_ID = @P_TRACE_ID,
                 @O_REASON = @completeReason OUTPUT, @O_TRANSACTION_STATUS = @completeStatus OUTPUT;
        ELSE
            EXEC sny.COMPLETE_PAYOUT_BY_MESSAGE @P_TRANSACTION_ID = @P_TRANSACTION_ID,
                 @P_PROVIDER_REFERENCE = @messageReference, @P_RESOLVED_BY = @P_ATTACHED_BY,
                 @P_RESOLUTION_NOTE = @P_REASON, @P_TRACE_ID = @P_TRACE_ID,
                 @O_REASON = @completeReason OUTPUT, @O_TRANSACTION_STATUS = @completeStatus OUTPUT;
        IF @completeReason IS NOT NULL
        BEGIN
            SET @O_REASON = 'NOT_OPEN';
            SET @O_STATUS_CODE = '400';
            SET @O_STATUS_MESSAGE = 'This message cannot settle that transaction';
            RETURN;
        END;
        SET @O_TRANSACTION_STATUS = 'COMPLETED';

        UPDATE sny.inboundMessage
        SET messageStatusCode = 'MATCHED',
            gatewayTransactionId = @P_TRANSACTION_ID,
            reviewedBy = @P_ATTACHED_BY,
            reviewNote = @P_REASON,
            updatedAt = SYSUTCDATETIME()
        WHERE id = @P_MESSAGE_ID;
        SET @O_MESSAGE_STATUS = 'MATCHED';

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        THROW;
    END CATCH
END
GO

-- U-ADM.44: an operator closes a message of the review queue (UNMATCHED or UNPARSED) with a note: DISMISSED (final).
-- '404' unknown; 'NOT_IN_REVIEW' with @O_MESSAGE_STATUS. The service runs it in the transaction of its audit row.
CREATE OR ALTER PROCEDURE sny.DISMISS_MESSAGE
    @P_MESSAGE_ID       BIGINT,
    @P_DISMISSED_BY     NVARCHAR(129),
    @P_REASON           NVARCHAR(1001),
    @O_REASON           VARCHAR(32)   = NULL OUTPUT,
    @O_MESSAGE_STATUS   VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE      NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE   NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    BEGIN TRY
        SET @O_REASON = NULL;
        SET @O_MESSAGE_STATUS = NULL;
        UPDATE sny.inboundMessage
        SET messageStatusCode = 'DISMISSED',
            reviewedBy = @P_DISMISSED_BY,
            reviewNote = @P_REASON,
            updatedAt = SYSUTCDATETIME()
        WHERE id = @P_MESSAGE_ID
          AND messageStatusCode IN ('UNMATCHED', 'UNPARSED');
        DECLARE @rows INT = @@ROWCOUNT;

        SELECT @O_MESSAGE_STATUS = messageStatusCode FROM sny.inboundMessage WHERE id = @P_MESSAGE_ID;
        IF @O_MESSAGE_STATUS IS NULL
        BEGIN
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = 'Message not found';
            RETURN;
        END;
        IF @rows = 0
        BEGIN
            SET @O_REASON = 'NOT_IN_REVIEW';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'This message is not waiting for review';
            RETURN;
        END;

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

-- U-ADM.45: the UNPARSED and UNMATCHED messages (all; of @P_PROVIDER_ID; and/or only @P_MESSAGE_IDS when
-- @P_HAS_MESSAGE_IDS = 1) go back to RECEIVED with processAttempts 0 and no note, so MessageProcessingJob runs them
-- through the current templates. Messages of other states are skipped. @O_ROWS the number re-queued. The service runs
-- it in the transaction of its audit row.
CREATE OR ALTER PROCEDURE sny.REQUEUE_MESSAGES
    @P_PROVIDER_ID        BIGINT,
    @P_HAS_MESSAGE_IDS    BIT,
    @P_MESSAGE_IDS        sny.ID_TVP READONLY,
    @O_ROWS               INT           = NULL OUTPUT,
    @O_STATUS_CODE        NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE     NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    BEGIN TRY
        UPDATE m
        SET messageStatusCode = 'RECEIVED',
            processAttempts = 0,
            reviewNote = NULL,
            updatedAt = SYSUTCDATETIME()
        FROM sny.inboundMessage m
        WHERE m.messageStatusCode IN ('UNPARSED', 'UNMATCHED')
          AND (@P_PROVIDER_ID IS NULL OR m.providerId = @P_PROVIDER_ID)
          AND (@P_HAS_MESSAGE_IDS = 0 OR m.id IN (SELECT id FROM @P_MESSAGE_IDS));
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
