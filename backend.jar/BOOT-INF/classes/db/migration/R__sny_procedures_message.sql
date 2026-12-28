-- ============================================================================================================
-- R: gateway procedures of module "message" (U-DEV.03, U-ADM.41–42):
-- store the SMS a phone forwards, process one message (match it
-- to the one transaction it settles), record a processing failure, and the operator's reads. Called by
-- repo/message/*Repo. Conventions as R__sny_procedures_client.sql. The template classification happens in Java
-- (TemplateMatcher); the match and both state changes happen here, in one transaction. The double-credit
-- guards are in the database: the conditional status update of the transaction, the filtered unique index
-- UQ_inboundMessage_reference, and the same-SMS rule for providers whose SMS carries no receipt number.
-- ============================================================================================================

-- One message as the admin reads show it (MessageSummary and Message, without the text): the row with
-- the codes of its client, phone, provider, template and transaction. Read by the procedures of this file and by
-- GET_TRANSACTION_DETAIL.
CREATE OR ALTER VIEW sny.inboundMessageView
AS
SELECT m.id, m.clientId, c.code AS clientCode, m.deviceId, d.deviceCode, m.providerId, p.code AS providerCode,
       m.senderId, m.messageStatusCode, ms.isFinal, ms.needsReview, m.messageTypeCode, m.parsedAmount,
       m.parsedPayerPhone, m.parsedReceiverPhone, m.parsedProviderReference, m.parsedTransactionTime, m.parsedBalance,
       m.gatewayTransactionId, t.transactionReference, mt.code AS matchedTemplateCode, m.processAttempts,
       m.reviewedBy, m.reviewNote, m.deviceReceivedAt, m.createdAt
FROM sny.inboundMessage m
JOIN sny.client c ON c.id = m.clientId
JOIN sny.device d ON d.id = m.deviceId
JOIN sny.messageStatus ms ON ms.code = m.messageStatusCode
LEFT JOIN sny.provider p ON p.id = m.providerId
LEFT JOIN sny.gatewayTransaction t ON t.id = m.gatewayTransactionId
LEFT JOIN sny.messageTemplate mt ON mt.id = m.messageTemplateId;
GO

-- U-DEV.03: stores one forwarded batch of the phone @P_DEVICE_ID of client @P_CLIENT_ID in one statement and
-- marks the phone seen. A message already stored for this phone (same messageHash and deviceReceivedAt; also twice in
-- one batch) is not stored again: its first id answers with isDuplicate = 1. The provider is the active provider of the
-- phone's active listen rows whose sender ids contain the message's sender (the lowest provider id when two would);
-- none → the row is stored REJECTED (final), else RECEIVED. 'NO_LISTEN_LIST' when the phone listens for no active
-- provider at all (nothing stored). The existence check holds a key-range lock, so two parallel calls with the same
-- message store it once. RS1 per request index: messageId, isDuplicate, messageStatusCode, providerId.
CREATE OR ALTER PROCEDURE sny.INSERT_INBOUND_MESSAGES
    @P_DEVICE_ID          BIGINT,
    @P_CLIENT_ID          BIGINT,
    @P_MESSAGES           sny.INBOUND_MESSAGE_TVP READONLY,
    @O_REASON             VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE        NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE     NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    DECLARE @ownTransaction BIT = 0;
    BEGIN TRY
        SET @O_REASON = NULL;
        UPDATE sny.device
        SET lastSeenAt = SYSUTCDATETIME()
        WHERE id = @P_DEVICE_ID
          AND clientId = @P_CLIENT_ID;

        DECLARE @listeners TABLE (providerId BIGINT PRIMARY KEY, smsSenderIds NVARCHAR(200));
        INSERT INTO @listeners (providerId, smsSenderIds)
        SELECT p.id, p.smsSenderIds
        FROM sny.devicePayinProvider dp
        JOIN sny.device d ON d.id = dp.deviceId
        JOIN sny.provider p ON p.id = dp.providerId
        WHERE dp.deviceId = @P_DEVICE_ID
          AND d.clientId = @P_CLIENT_ID
          AND dp.isActive = 1
          AND p.isActive = 1;
        IF NOT EXISTS (SELECT 1 FROM @listeners)
        BEGIN
            SET @O_REASON = 'NO_LISTEN_LIST';
            SET @O_STATUS_CODE = '403';
            SET @O_STATUS_MESSAGE = 'This phone listens for no provider';
            RETURN;
        END;

        -- the first occurrence of each message of the batch, with the provider its sender belongs to
        DECLARE @firsts TABLE (messageIndex INT PRIMARY KEY, providerId BIGINT NULL);
        INSERT INTO @firsts (messageIndex, providerId)
        SELECT m.messageIndex, sender.providerId
        FROM @P_MESSAGES m
        OUTER APPLY (SELECT TOP (1) l.providerId
                     FROM @listeners l
                     WHERE EXISTS (SELECT 1 FROM STRING_SPLIT(l.smsSenderIds, ',') s
                                   WHERE LTRIM(RTRIM(s.value)) = m.senderId)
                     ORDER BY l.providerId) AS sender
        WHERE m.messageIndex = (SELECT MIN(same.messageIndex) FROM @P_MESSAGES same
                                WHERE same.messageHash = m.messageHash
                                  AND same.deviceReceivedAt = m.deviceReceivedAt);

        IF @@TRANCOUNT = 0
        BEGIN
            BEGIN TRANSACTION;
            SET @ownTransaction = 1;
        END;

        DECLARE @stored TABLE (id BIGINT PRIMARY KEY, messageHash CHAR(64), deviceReceivedAt DATETIME2(3));
        INSERT INTO sny.inboundMessage (clientId, deviceId, providerId, senderId, messageText, messageHash,
                                        deviceReceivedAt, messageStatusCode)
        OUTPUT inserted.id, inserted.messageHash, inserted.deviceReceivedAt INTO @stored (id, messageHash, deviceReceivedAt)
        SELECT @P_CLIENT_ID, @P_DEVICE_ID, f.providerId, m.senderId, m.messageText, m.messageHash, m.deviceReceivedAt,
               CASE WHEN f.providerId IS NULL THEN 'REJECTED' ELSE 'RECEIVED' END
        FROM @firsts f
        JOIN @P_MESSAGES m ON m.messageIndex = f.messageIndex
        WHERE NOT EXISTS (SELECT 1
                          FROM sny.inboundMessage existing WITH (UPDLOCK, HOLDLOCK)
                          WHERE existing.deviceId = @P_DEVICE_ID
                            AND existing.messageHash = m.messageHash
                            AND existing.deviceReceivedAt = m.deviceReceivedAt);

        IF @ownTransaction = 1
            COMMIT TRANSACTION;
        SET @ownTransaction = 0;

        SELECT m.messageIndex, e.id AS messageId,
               CAST(CASE WHEN s.id IS NOT NULL AND f.messageIndex IS NOT NULL THEN 0 ELSE 1 END AS BIT) AS isDuplicate,
               e.messageStatusCode, e.providerId
        FROM @P_MESSAGES m
        JOIN sny.inboundMessage e ON e.deviceId = @P_DEVICE_ID
                                 AND e.messageHash = m.messageHash
                                 AND e.deviceReceivedAt = m.deviceReceivedAt
        LEFT JOIN @stored s ON s.id = e.id
        LEFT JOIN @firsts f ON f.messageIndex = m.messageIndex
        ORDER BY m.messageIndex;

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

-- MessageProcessingJob: up to @P_BATCH_SIZE RECEIVED messages with an id above @P_AFTER_ID, oldest first, so
-- one run reads each message once. Rows another processor holds right now are skipped (READPAST); the claim itself is
-- the conditional status check in PROCESS_INBOUND_MESSAGE. RS1 the messages.
CREATE OR ALTER PROCEDURE sny.CLAIM_RECEIVED_MESSAGES
    @P_BATCH_SIZE       INT,
    @P_AFTER_ID         BIGINT,
    @O_STATUS_CODE      NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE   NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        SELECT TOP (@P_BATCH_SIZE) id, providerId, senderId, messageText, createdAt
        FROM sny.inboundMessage WITH (READPAST)
        WHERE messageStatusCode = 'RECEIVED'
          AND id > @P_AFTER_ID
        ORDER BY id;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- One message, one call, inside the caller's transaction: the service classified the text and
-- passes the template code (null: none matched) and the parsed fields. The message is locked and must still be
-- RECEIVED (else 'NOT_RECEIVED' with @O_MESSAGE_STATUS: another processor was first). No template → UNPARSED; an
-- IGNORED template → IGNORED; a payment SMS is matched:
-- * its provider receipt already settled a transaction, or (no receipt printed) the same SMS of the same phone
--   received within @P_GRACE_SECONDS already MATCHED → UNMATCHED with a note naming it;
-- * PAYIN_RECEIVED: the oldest AWAITING_PAYMENT pay-in of the provider on the phone that received the SMS, with the
--   same amount, the payer equal on the last localNumberLength digits, created at most @P_GRACE_SECONDS after the
--   phone's receivedAt → COMPLETE_PAYIN_BY_MESSAGE;
-- * PAYOUT_SENT: the oldest IN_PROGRESS / AWAITING_CONFIRMATION / MANUAL_REVIEW pay-out of the provider that this
--   phone ran, with the same amount and receiver, claimed at most @P_GRACE_SECONDS after receivedAt →
--   COMPLETE_PAYOUT_BY_MESSAGE (resolvedBy @P_ACTOR when it waited in MANUAL_REVIEW);
-- * none fits (or every fitting one was taken by a parallel message) → UNMATCHED (review queue).
-- A parallel message with the same receipt that commits first makes the MATCHED update fail on
-- UQ_inboundMessage_reference: the whole call rolls back and the service runs it again (it is then UNMATCHED).
-- RS1 the callback of the completed transaction (none otherwise).
CREATE OR ALTER PROCEDURE sny.PROCESS_INBOUND_MESSAGE
    @P_MESSAGE_ID           BIGINT,
    @P_TEMPLATE_CODE        VARCHAR(65),
    @P_MESSAGE_TYPE_CODE    VARCHAR(33),
    @P_AMOUNT               DECIMAL(28,8),
    @P_PAYER_PHONE          VARCHAR(21),
    @P_RECEIVER_PHONE       VARCHAR(21),
    @P_PROVIDER_REFERENCE   NVARCHAR(101),
    @P_TRANSACTION_TIME     NVARCHAR(65),
    @P_BALANCE              DECIMAL(28,8),
    @P_GRACE_SECONDS        INT,
    @P_ACTOR                NVARCHAR(129),
    @P_TRACE_ID             VARCHAR(65),
    @O_REASON               VARCHAR(32)   = NULL OUTPUT,
    @O_MESSAGE_STATUS       VARCHAR(32)   = NULL OUTPUT,
    @O_TRANSACTION_ID       BIGINT        = NULL OUTPUT,
    @O_STATUS_CODE          NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE       NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    IF @@TRANCOUNT = 0 AND (@@OPTIONS & 2) = 0
    BEGIN
        SET @O_STATUS_CODE = '400';
        SET @O_STATUS_MESSAGE = 'PROCESS_INBOUND_MESSAGE runs inside the caller''s transaction (callback bodies are stored in it)';
        RETURN;
    END;
    BEGIN TRY
        SET @O_REASON = NULL;
        SET @O_MESSAGE_STATUS = NULL;
        SET @O_TRANSACTION_ID = NULL;
        DECLARE @providerId BIGINT, @deviceId BIGINT, @messageHash CHAR(64), @receivedAt DATETIME2(3);
        SELECT @O_MESSAGE_STATUS = messageStatusCode, @providerId = providerId, @deviceId = deviceId,
               @messageHash = messageHash, @receivedAt = deviceReceivedAt
        FROM sny.inboundMessage WITH (UPDLOCK, ROWLOCK)
        WHERE id = @P_MESSAGE_ID;

        IF @O_MESSAGE_STATUS IS NULL
        BEGIN
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Message ', @P_MESSAGE_ID, ' does not exist');
            RETURN;
        END;
        IF @O_MESSAGE_STATUS <> 'RECEIVED'
        BEGIN
            SET @O_REASON = 'NOT_RECEIVED';
            SET @O_STATUS_CODE = '200';
            SET @O_STATUS_MESSAGE = 'OK';
            RETURN;
        END;

        DECLARE @now DATETIME2(3) = SYSUTCDATETIME();
        UPDATE sny.inboundMessage
        SET messageTemplateId = (SELECT id FROM sny.messageTemplate
                                 WHERE providerId = @providerId AND code = @P_TEMPLATE_CODE),
            messageTypeCode = @P_MESSAGE_TYPE_CODE,
            parsedAmount = @P_AMOUNT,
            parsedPayerPhone = @P_PAYER_PHONE,
            parsedReceiverPhone = @P_RECEIVER_PHONE,
            parsedProviderReference = @P_PROVIDER_REFERENCE,
            parsedTransactionTime = @P_TRANSACTION_TIME,
            parsedBalance = @P_BALANCE,
            updatedAt = @now
        WHERE id = @P_MESSAGE_ID;

        DECLARE @newStatus VARCHAR(32), @note NVARCHAR(1000);
        IF @P_MESSAGE_TYPE_CODE IS NULL
            SET @newStatus = 'UNPARSED';
        ELSE IF @P_MESSAGE_TYPE_CODE = 'IGNORED'
            SET @newStatus = 'IGNORED';
        ELSE IF @P_MESSAGE_TYPE_CODE NOT IN ('PAYIN_RECEIVED', 'PAYOUT_SENT')
            SET @newStatus = 'UNPARSED';

        DECLARE @transactionType VARCHAR(32) =
            CASE WHEN @P_MESSAGE_TYPE_CODE = 'PAYIN_RECEIVED' THEN 'PAYIN' ELSE 'PAYOUT' END;

        -- guard: one provider receipt settles one transaction (also when two phones forward the same SMS)
        IF @newStatus IS NULL AND @P_PROVIDER_REFERENCE IS NOT NULL
        BEGIN
            DECLARE @settledReference VARCHAR(20);
            SELECT TOP (1) @settledReference = t.transactionReference
            FROM sny.gatewayTransaction t
            WHERE t.providerId = @providerId
              AND t.transactionTypeCode = @transactionType
              AND t.providerReference = @P_PROVIDER_REFERENCE;
            IF @settledReference IS NOT NULL
            BEGIN
                SET @newStatus = 'UNMATCHED';
                SET @note = CONCAT('Provider receipt ', @P_PROVIDER_REFERENCE, ' already settled ', @settledReference);
            END;
        END;

        -- guard: a receipt-less SMS of the same phone that already settled a transaction is the same SMS
        IF @newStatus IS NULL AND @P_PROVIDER_REFERENCE IS NULL
        BEGIN
            DECLARE @sameMessageId BIGINT, @sameReference VARCHAR(20);
            SELECT TOP (1) @sameMessageId = same.id, @sameReference = t.transactionReference
            FROM sny.inboundMessage same
            JOIN sny.gatewayTransaction t ON t.id = same.gatewayTransactionId
            WHERE same.deviceId = @deviceId
              AND same.messageHash = @messageHash
              AND same.messageStatusCode = 'MATCHED'
              AND same.id <> @P_MESSAGE_ID
              AND same.deviceReceivedAt BETWEEN DATEADD(SECOND, -@P_GRACE_SECONDS, @receivedAt)
                                            AND DATEADD(SECOND, @P_GRACE_SECONDS, @receivedAt);
            IF @sameMessageId IS NOT NULL
            BEGIN
                SET @newStatus = 'UNMATCHED';
                SET @note = CONCAT('The same SMS as message ', @sameMessageId, ' already settled ', @sameReference);
            END;
        END;

        IF @newStatus IS NULL
        BEGIN
            DECLARE @localNumberLength INT;
            SELECT @localNumberLength = localNumberLength FROM sny.provider WHERE id = @providerId;
            DECLARE @latestStart DATETIME2(3) = DATEADD(SECOND, @P_GRACE_SECONDS, @receivedAt);
            DECLARE @candidateId BIGINT, @completeReason VARCHAR(32), @completeStatus VARCHAR(32);
            DECLARE @tries INT = 0;
            -- a candidate a parallel message completed first is skipped: the next one is tried (at most three)
            WHILE @O_TRANSACTION_ID IS NULL AND @tries < 3
            BEGIN
                SET @tries = @tries + 1;
                SET @candidateId = NULL;
                IF @transactionType = 'PAYIN'
                BEGIN
                    SELECT TOP (1) @candidateId = t.id
                    FROM sny.gatewayTransaction t
                    WHERE t.providerId = @providerId
                      AND t.deviceId = @deviceId
                      AND t.amount = @P_AMOUNT
                      AND t.transactionTypeCode = 'PAYIN'
                      AND t.transactionStatusCode = 'AWAITING_PAYMENT'
                      AND RIGHT(t.customerPhone, @localNumberLength) = RIGHT(@P_PAYER_PHONE, @localNumberLength)
                      AND t.createdAt <= @latestStart
                    ORDER BY t.createdAt, t.id;
                    IF @candidateId IS NULL
                        BREAK;
                    EXEC sny.COMPLETE_PAYIN_BY_MESSAGE @P_TRANSACTION_ID = @candidateId,
                         @P_PROVIDER_REFERENCE = @P_PROVIDER_REFERENCE, @P_IS_EXPIRED_ALLOWED = 0,
                         @P_RESOLVED_BY = NULL, @P_RESOLUTION_NOTE = NULL, @P_TRACE_ID = @P_TRACE_ID,
                         @O_REASON = @completeReason OUTPUT, @O_TRANSACTION_STATUS = @completeStatus OUTPUT;
                END
                ELSE
                BEGIN
                    SELECT TOP (1) @candidateId = t.id
                    FROM sny.gatewayTransaction t
                    WHERE t.providerId = @providerId
                      AND t.deviceId = @deviceId
                      AND t.amount = @P_AMOUNT
                      AND t.transactionTypeCode = 'PAYOUT'
                      AND t.transactionStatusCode IN ('IN_PROGRESS', 'AWAITING_CONFIRMATION', 'MANUAL_REVIEW')
                      AND RIGHT(t.customerPhone, @localNumberLength) = RIGHT(@P_RECEIVER_PHONE, @localNumberLength)
                      AND t.claimedAt <= @latestStart
                    ORDER BY t.createdAt, t.id;
                    IF @candidateId IS NULL
                        BREAK;
                    EXEC sny.COMPLETE_PAYOUT_BY_MESSAGE @P_TRANSACTION_ID = @candidateId,
                         @P_PROVIDER_REFERENCE = @P_PROVIDER_REFERENCE, @P_RESOLVED_BY = @P_ACTOR,
                         @P_RESOLUTION_NOTE = NULL, @P_TRACE_ID = @P_TRACE_ID,
                         @O_REASON = @completeReason OUTPUT, @O_TRANSACTION_STATUS = @completeStatus OUTPUT;
                END;
                IF @completeReason IS NULL
                    SET @O_TRANSACTION_ID = @candidateId;
            END;

            IF @O_TRANSACTION_ID IS NOT NULL
                SET @newStatus = 'MATCHED';
            ELSE
            BEGIN
                SET @newStatus = 'UNMATCHED';
                SET @note = CASE WHEN @transactionType = 'PAYIN'
                                 THEN N'No open pay-in fits (provider, cashier phone, amount, payer and time must agree)'
                                 ELSE N'No running pay-out fits (provider, phone, amount, receiver and time must agree)' END;
            END;
        END;

        UPDATE sny.inboundMessage
        SET messageStatusCode = @newStatus,
            gatewayTransactionId = @O_TRANSACTION_ID,
            reviewNote = @note,
            updatedAt = @now
        WHERE id = @P_MESSAGE_ID;
        SET @O_MESSAGE_STATUS = @newStatus;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        THROW;
    END CATCH
END
GO

-- Processing message @P_MESSAGE_ID failed with an exception (its transaction was rolled back). The attempt
-- is counted; at @P_MAX_ATTEMPTS the row is left UNPARSED with the error as its note (review queue), so a poison
-- message neither blocks the queue nor vanishes. Only a RECEIVED row changes. @O_MESSAGE_STATUS its status after.
CREATE OR ALTER PROCEDURE sny.RECORD_MESSAGE_FAILURE
    @P_MESSAGE_ID       BIGINT,
    @P_ERROR            NVARCHAR(1001),
    @P_MAX_ATTEMPTS     INT,
    @O_MESSAGE_STATUS   VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE      NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE   NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        UPDATE sny.inboundMessage
        SET processAttempts = processAttempts + 1,
            messageStatusCode = CASE WHEN processAttempts + 1 >= @P_MAX_ATTEMPTS THEN 'UNPARSED'
                                     ELSE messageStatusCode END,
            reviewNote = CASE WHEN processAttempts + 1 >= @P_MAX_ATTEMPTS
                              THEN CONCAT(N'Processing failed ', processAttempts + 1, N' times: ', @P_ERROR)
                              ELSE reviewNote END,
            updatedAt = SYSUTCDATETIME()
        WHERE id = @P_MESSAGE_ID
          AND messageStatusCode = 'RECEIVED';

        SELECT @O_MESSAGE_STATUS = messageStatusCode FROM sny.inboundMessage WHERE id = @P_MESSAGE_ID;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-ADM.41: one page of messages, newest first. Every filter is optional; the service sets the window (from inclusive,
-- to exclusive). @P_STATUSES is a comma-separated list of status codes; @P_NEEDS_REVIEW 1 = UNMATCHED or UNPARSED,
-- 0 = every other status; @P_PROVIDER_REFERENCE the exact receipt number. RS1 the page (sny.inboundMessageView
-- columns), RS2 the total.
CREATE OR ALTER PROCEDURE sny.SEARCH_MESSAGES
    @P_CLIENT_ID            BIGINT,
    @P_DEVICE_ID            BIGINT,
    @P_PROVIDER_ID          BIGINT,
    @P_STATUSES             VARCHAR(400),
    @P_NEEDS_REVIEW         BIT,
    @P_PROVIDER_REFERENCE   NVARCHAR(100),
    @P_FROM                 DATETIME2(3),
    @P_TO                   DATETIME2(3),
    @P_OFFSET               INT,
    @P_SIZE                 INT,
    @O_STATUS_CODE          NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE       NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        DECLARE @matching TABLE (id BIGINT PRIMARY KEY, createdAt DATETIME2(3));

        INSERT INTO @matching (id, createdAt)
        SELECT m.id, m.createdAt
        FROM sny.inboundMessage m
        JOIN sny.messageStatus ms ON ms.code = m.messageStatusCode
        WHERE (@P_CLIENT_ID IS NULL OR m.clientId = @P_CLIENT_ID)
          AND (@P_DEVICE_ID IS NULL OR m.deviceId = @P_DEVICE_ID)
          AND (@P_PROVIDER_ID IS NULL OR m.providerId = @P_PROVIDER_ID)
          AND (@P_STATUSES IS NULL
               OR m.messageStatusCode IN (SELECT CAST(value AS VARCHAR(32)) FROM STRING_SPLIT(@P_STATUSES, ',')))
          AND (@P_NEEDS_REVIEW IS NULL OR ms.needsReview = @P_NEEDS_REVIEW)
          AND (@P_PROVIDER_REFERENCE IS NULL OR m.parsedProviderReference = @P_PROVIDER_REFERENCE)
          AND (@P_FROM IS NULL OR m.createdAt >= @P_FROM)
          AND (@P_TO IS NULL OR m.createdAt < @P_TO)
        OPTION (RECOMPILE);

        SELECT v.*
        FROM (
            SELECT id, createdAt
            FROM @matching
            ORDER BY createdAt DESC, id DESC
            OFFSET @P_OFFSET ROWS FETCH NEXT @P_SIZE ROWS ONLY
        ) AS page
        JOIN sny.inboundMessageView v ON v.id = page.id
        ORDER BY page.createdAt DESC, page.id DESC;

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

-- U-ADM.42: RS1 the message with its text (empty when unknown); RS2 the candidates an operator may attach
-- it to: transactions of the same client and provider with the parsed amount, of the type the message fits (an
-- UNPARSED message has no amount, so none), that are open or became EXPIRED / CANCELLED within the last
-- @P_RECENT_HOURS hours; at most @P_MAX_CANDIDATES, oldest first (sny.transactionView columns). Read-only help.
CREATE OR ALTER PROCEDURE sny.GET_MESSAGE_DETAIL
    @P_MESSAGE_ID       BIGINT,
    @P_RECENT_HOURS     INT,
    @P_MAX_CANDIDATES   INT,
    @O_STATUS_CODE      NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE   NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        SELECT v.*, m.messageText
        FROM sny.inboundMessageView v
        JOIN sny.inboundMessage m ON m.id = v.id
        WHERE v.id = @P_MESSAGE_ID;

        DECLARE @clientId BIGINT, @providerId BIGINT, @messageType VARCHAR(32), @amount DECIMAL(28,8);
        SELECT @clientId = clientId, @providerId = providerId, @messageType = messageTypeCode,
               @amount = parsedAmount
        FROM sny.inboundMessage
        WHERE id = @P_MESSAGE_ID;
        DECLARE @recentSince DATETIME2(3) = DATEADD(HOUR, -@P_RECENT_HOURS, SYSUTCDATETIME());

        SELECT TOP (@P_MAX_CANDIDATES) v.*
        FROM sny.transactionView v
        WHERE v.clientId = @clientId
          AND v.providerId = @providerId
          AND v.amount = @amount
          AND ((@messageType = 'PAYIN_RECEIVED' AND v.transactionTypeCode = 'PAYIN')
               OR (@messageType = 'PAYOUT_SENT' AND v.transactionTypeCode = 'PAYOUT'))
          AND (v.isFinal = 0
               OR (v.transactionStatusCode IN ('EXPIRED', 'CANCELLED') AND v.completedAt >= @recentSince))
        ORDER BY v.createdAt, v.id;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO
