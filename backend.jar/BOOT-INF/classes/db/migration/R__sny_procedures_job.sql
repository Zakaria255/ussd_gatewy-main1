-- ============================================================================================================
-- R: gateway procedures of module "job" (U-DEV.04–07): a cashier phone claims a pay-out or name check, reports every step, and the gateway
-- decides. Called by repo/job/JobRepo. Conventions as R__sny_procedures_client.sql.
--
-- The never-dial-twice rule lives in ONE place, the function sny.JOB_END_STATE: a pay-out whose commit step was
-- handed to a phone (commitHandedAt) is never queued again. RECORD_STEP_RESULT sets commitHandedAt in the same
-- statement that answers CONTINUE towards the commit step, so the dangerous window is closed before the phone can act;
-- CK_gatewayTransaction_neverRequeuedAfterCommit is the last line.
--
-- Locking: every procedure that changes a job takes the transaction row first (UPDLOCK) and its steps second, in that
-- order everywhere. A claim first writes the phone's lastSeenAt, which serialises the claims of one phone, so one phone
-- never holds two jobs. CLAIM_NEXT_JOB, RECORD_STEP_RESULT and ABORT_JOB run only inside the caller's transaction: the
-- service stores the resolved steps (claim) or the callback bodies (final states) in that same transaction.
-- ============================================================================================================

-- Where a job goes when its attempt ends without success, and the failure reason it keeps.
--   @P_IS_RETRYABLE      1 = another attempt may fix it (no screen, dial failure, unexpected or unknown screen, abort,
--                        silent phone, a retryable failure template); 0 = the provider gave a final no
--   @P_IS_PROVIDER_ANSWER 1 = the provider answered with a failure screen (it said no money moved)
-- A pay-out whose commit step was handed out: a failure screen fails it, anything else goes to a person. Otherwise: a
-- retryable end with an attempt left is queued again; the rest fails (ATTEMPTS_EXHAUSTED when only the attempts ran
-- out). A name check has no commit step, so it is queued again or failed, never sent to a person.
CREATE OR ALTER FUNCTION sny.JOB_END_STATE (
    @P_TRANSACTION_TYPE_CODE  VARCHAR(32),
    @P_COMMIT_HANDED_AT       DATETIME2(3),
    @P_ATTEMPT_COUNT          INT,
    @P_MAX_ATTEMPTS           INT,
    @P_IS_RETRYABLE           BIT,
    @P_IS_PROVIDER_ANSWER     BIT,
    @P_FAILURE_REASON_CODE    VARCHAR(32)
)
RETURNS TABLE
AS
RETURN
    SELECT decision.endState,
           CASE WHEN decision.endState = 'QUEUED' THEN NULL
                WHEN decision.isExhausted = 1 THEN 'ATTEMPTS_EXHAUSTED'
                ELSE @P_FAILURE_REASON_CODE END AS failureReasonCode
    FROM (
        SELECT CASE
                   WHEN @P_TRANSACTION_TYPE_CODE = 'PAYOUT' AND @P_COMMIT_HANDED_AT IS NOT NULL
                        AND @P_IS_PROVIDER_ANSWER = 1 THEN 'FAILED'
                   WHEN @P_TRANSACTION_TYPE_CODE = 'PAYOUT' AND @P_COMMIT_HANDED_AT IS NOT NULL THEN 'MANUAL_REVIEW'
                   WHEN @P_IS_RETRYABLE = 1 AND @P_ATTEMPT_COUNT < @P_MAX_ATTEMPTS THEN 'QUEUED'
                   ELSE 'FAILED'
               END AS endState,
               CASE
                   WHEN @P_TRANSACTION_TYPE_CODE = 'PAYOUT' AND @P_COMMIT_HANDED_AT IS NOT NULL THEN 0
                   WHEN @P_IS_RETRYABLE = 1 AND @P_ATTEMPT_COUNT >= @P_MAX_ATTEMPTS THEN 1
                   ELSE 0
               END AS isExhausted
    ) AS decision;
GO

-- U-DEV.04: the phone's running job again (@O_IS_NEW_CLAIM = 0), or the oldest QUEUED job of its
-- client and USSD provider of a type it may run, claimed in one conditional UPDATE (@O_IS_NEW_CLAIM = 1); nothing to
-- do = no rows. RS1 the job with the phone's USSD number and encrypted PIN; RS2 its steps: for a running job the
-- steps of its attempt (inputValue as stored), for a new claim the flow's steps as they are now (inputValue = the
-- flow's inputTemplate, which the service resolves and stores with INSERT_TRANSACTION_STEPS in this transaction).
-- 'NO_CAPABILITY' when the phone dials for no provider or may run neither type. Marks the phone seen.
CREATE OR ALTER PROCEDURE sny.CLAIM_NEXT_JOB
    @P_DEVICE_ID        BIGINT,
    @P_CLIENT_ID        BIGINT,
    @O_IS_NEW_CLAIM     BIT           = NULL OUTPUT,
    @O_REASON           VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE      NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE   NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    IF @@TRANCOUNT = 0 AND (@@OPTIONS & 2) = 0
    BEGIN
        SET @O_STATUS_CODE = '400';
        SET @O_STATUS_MESSAGE = 'CLAIM_NEXT_JOB runs inside the caller''s transaction (its steps are stored in it)';
        RETURN;
    END;
    BEGIN TRY
        DECLARE @now DATETIME2(3) = SYSUTCDATETIME();
        SET @O_IS_NEW_CLAIM = 0;
        SET @O_REASON = NULL;

        -- also the per-phone lock: a second claim of the same phone waits here until this one commits
        UPDATE sny.device
        SET lastSeenAt = @now
        WHERE id = @P_DEVICE_ID
          AND clientId = @P_CLIENT_ID;

        DECLARE @providerId BIGINT, @canExecutePayout BIT, @canExecuteNameCheck BIT, @isProviderActive BIT;
        SELECT @providerId = d.ussdProviderId,
               @canExecutePayout = d.canExecutePayout,
               @canExecuteNameCheck = d.canExecuteNameCheck,
               @isProviderActive = p.isActive
        FROM sny.device d
        LEFT JOIN sny.provider p ON p.id = d.ussdProviderId
        WHERE d.id = @P_DEVICE_ID
          AND d.clientId = @P_CLIENT_ID;

        IF @providerId IS NULL OR (@canExecutePayout = 0 AND @canExecuteNameCheck = 0)
        BEGIN
            SET @O_REASON = 'NO_CAPABILITY';
            SET @O_STATUS_CODE = '400';
            SET @O_STATUS_MESSAGE = 'This phone dials USSD for no provider';
            RETURN;
        END;

        DECLARE @transactionId BIGINT;
        SELECT @transactionId = id
        FROM sny.gatewayTransaction
        WHERE deviceId = @P_DEVICE_ID
          AND transactionStatusCode = 'IN_PROGRESS';
        SET @O_IS_NEW_CLAIM = 0;

        IF @transactionId IS NULL AND @isProviderActive = 1
        BEGIN
            DECLARE @claimed TABLE (id BIGINT PRIMARY KEY);
            -- the index hint is for correctness, not speed: in claim order the seek stops at the first free row, so
            -- the claim never holds update locks on other queued jobs that the phones claiming beside it need (V1352)
            WITH nextJob AS (
                SELECT TOP (1) id, transactionStatusCode, deviceId, claimedAt, lastDeviceActivityAt, attemptCount,
                       updatedAt, rowVersion
                FROM sny.gatewayTransaction WITH (UPDLOCK, READPAST, ROWLOCK, INDEX(IX_gatewayTransaction_queue))
                WHERE providerId = @providerId
                  AND clientId = @P_CLIENT_ID
                  AND transactionStatusCode = 'QUEUED'
                  AND expiresAt > @now
                  AND ((transactionTypeCode = 'PAYOUT' AND @canExecutePayout = 1)
                       OR (transactionTypeCode = 'NAME_CHECK' AND @canExecuteNameCheck = 1))
                ORDER BY id
            )
            UPDATE nextJob
            SET transactionStatusCode = 'IN_PROGRESS',
                deviceId = @P_DEVICE_ID,
                claimedAt = @now,
                lastDeviceActivityAt = NULL,
                attemptCount = attemptCount + 1,
                updatedAt = @now,
                rowVersion = rowVersion + 1
            OUTPUT inserted.id INTO @claimed (id);

            SELECT @transactionId = id FROM @claimed;
            IF @transactionId IS NOT NULL
                SET @O_IS_NEW_CLAIM = 1;
        END;

        SELECT t.id, t.transactionReference, t.transactionTypeCode, t.transactionStatusCode, t.attemptCount,
               t.providerId, p.code AS providerCode, t.customerPhone, t.amount, d.ussdPhoneNumber, d.pinEncrypted
        FROM sny.gatewayTransaction t
        JOIN sny.provider p ON p.id = t.providerId
        JOIN sny.device d ON d.id = @P_DEVICE_ID
        WHERE t.id = @transactionId;

        IF @O_IS_NEW_CLAIM = 1
            SELECT s.stepNumber, s.stepTypeCode, s.inputTemplate AS inputValue, s.expectedScreenText, s.isCommitStep,
                   'PENDING' AS stepStatusCode
            FROM sny.ussdFlowStep s
            JOIN sny.gatewayTransaction t ON t.ussdFlowId = s.ussdFlowId
            WHERE t.id = @transactionId
            ORDER BY s.stepNumber;
        ELSE
            SELECT s.stepNumber, s.stepTypeCode, s.inputValue, s.expectedScreenText, s.isCommitStep, s.stepStatusCode
            FROM sny.transactionStep s
            JOIN sny.gatewayTransaction t ON t.id = s.gatewayTransactionId AND t.attemptCount = s.attemptNumber
            WHERE t.id = @transactionId
            ORDER BY s.stepNumber;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        THROW;
    END CATCH
END
GO

-- The resolved steps of the attempt the phone just claimed: a PIN step stores the text {PIN}. Runs inside the
-- claim's transaction. '409' when the attempt already has steps.
CREATE OR ALTER PROCEDURE sny.INSERT_TRANSACTION_STEPS
    @P_TRANSACTION_ID   BIGINT,
    @P_ATTEMPT_NUMBER   INT,
    @P_STEPS            sny.TRANSACTION_STEP_TVP READONLY,
    @O_STATUS_CODE      NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE   NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF EXISTS (SELECT 1 FROM sny.transactionStep
                   WHERE gatewayTransactionId = @P_TRANSACTION_ID AND attemptNumber = @P_ATTEMPT_NUMBER)
        BEGIN
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = CONCAT('Attempt ', @P_ATTEMPT_NUMBER, ' already has its steps');
            RETURN;
        END;

        INSERT INTO sny.transactionStep (gatewayTransactionId, attemptNumber, stepNumber, stepTypeCode, inputValue,
                                         expectedScreenText, isCommitStep, stepStatusCode)
        SELECT @P_TRANSACTION_ID, @P_ATTEMPT_NUMBER, stepNumber, stepTypeCode, inputValue, expectedScreenText,
               isCommitStep, 'PENDING'
        FROM @P_STEPS;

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

-- U-DEV.06: the phone's running job (RS1, same columns as CLAIM_NEXT_JOB) and the steps of its attempt (RS2); no rows
-- when it has none. Changes no job; marks the phone seen.
CREATE OR ALTER PROCEDURE sny.GET_CURRENT_JOB
    @P_DEVICE_ID        BIGINT,
    @P_CLIENT_ID        BIGINT,
    @O_STATUS_CODE      NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE   NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        UPDATE sny.device
        SET lastSeenAt = SYSUTCDATETIME()
        WHERE id = @P_DEVICE_ID
          AND clientId = @P_CLIENT_ID;

        DECLARE @transactionId BIGINT;
        SELECT @transactionId = id
        FROM sny.gatewayTransaction
        WHERE deviceId = @P_DEVICE_ID
          AND clientId = @P_CLIENT_ID
          AND transactionStatusCode = 'IN_PROGRESS';

        SELECT t.id, t.transactionReference, t.transactionTypeCode, t.transactionStatusCode, t.attemptCount,
               t.providerId, p.code AS providerCode, t.customerPhone, t.amount, d.ussdPhoneNumber, d.pinEncrypted
        FROM sny.gatewayTransaction t
        JOIN sny.provider p ON p.id = t.providerId
        JOIN sny.device d ON d.id = t.deviceId
        WHERE t.id = @transactionId;

        SELECT s.stepNumber, s.stepTypeCode, s.inputValue, s.expectedScreenText, s.isCommitStep, s.stepStatusCode
        FROM sny.transactionStep s
        JOIN sny.gatewayTransaction t ON t.id = s.gatewayTransactionId AND t.attemptCount = s.attemptNumber
        WHERE t.id = @transactionId
        ORDER BY s.stepNumber;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-DEV.05, first read: the job as the phone reports on it, so the service can judge the screen before
-- RECORD_STEP_RESULT decides. RS1 the job when it is this phone's (its client and its deviceId; empty otherwise), RS2
-- the steps of @P_ATTEMPT_NUMBER (empty for an attempt that does not exist). Marks the phone seen.
CREATE OR ALTER PROCEDURE sny.GET_DEVICE_JOB
    @P_TRANSACTION_ID   BIGINT,
    @P_DEVICE_ID        BIGINT,
    @P_CLIENT_ID        BIGINT,
    @P_ATTEMPT_NUMBER   INT,
    @O_STATUS_CODE      NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE   NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        UPDATE sny.device
        SET lastSeenAt = SYSUTCDATETIME()
        WHERE id = @P_DEVICE_ID
          AND clientId = @P_CLIENT_ID;

        SELECT t.id, t.transactionReference, t.transactionTypeCode, t.transactionStatusCode, t.attemptCount,
               t.providerId, p.code AS providerCode, t.customerPhone, t.amount, d.ussdPhoneNumber,
               CAST(NULL AS VARCHAR(400)) AS pinEncrypted
        FROM sny.gatewayTransaction t
        JOIN sny.provider p ON p.id = t.providerId
        JOIN sny.device d ON d.id = t.deviceId
        WHERE t.id = @P_TRANSACTION_ID
          AND t.clientId = @P_CLIENT_ID
          AND t.deviceId = @P_DEVICE_ID;

        SELECT s.stepNumber, s.stepTypeCode, s.inputValue, s.expectedScreenText, s.isCommitStep, s.stepStatusCode
        FROM sny.transactionStep s
        JOIN sny.gatewayTransaction t ON t.id = s.gatewayTransactionId
        WHERE t.id = @P_TRANSACTION_ID
          AND t.clientId = @P_CLIENT_ID
          AND t.deviceId = @P_DEVICE_ID
          AND s.attemptNumber = @P_ATTEMPT_NUMBER
        ORDER BY s.stepNumber;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-DEV.05 (rules 1–6): stores one step result and moves the job, under the job's row
-- lock. The service judged the screen first (ScreenJudge) and passes the verdict and the decision:
--   CONTINUE  the step is done; the phone runs the next one. When that next step is the commit step, commitHandedAt
--             is set in this same UPDATE ("handed out" is the last moment nothing was sent).
--   SUCCESS   the result step ended well: a pay-out is COMPLETED, or AWAITING_CONFIRMATION when its flow waits for the
--             provider's SMS; a name check is COMPLETED with the name.
--   END       the attempt ended without success: sny.JOB_END_STATE decides QUEUED, FAILED or MANUAL_REVIEW.
-- Refusals in @O_REASON: 'NOT_FOUND' (not this phone's job), 'NOT_RUNNING' (@O_TRANSACTION_STATUS: ended, or another
-- attempt), 'OUT_OF_ORDER' (@O_EXPECTED_STEP_NUMBER). 'REPEAT' = the exact report of an accepted step again: its stored
-- verdict is answered and nothing changes (the phone may retry after a lost answer). RS1 the callbacks of a final
-- state (QUEUE_CALLBACKS), whose bodies the service stores in this transaction.
CREATE OR ALTER PROCEDURE sny.RECORD_STEP_RESULT
    @P_TRANSACTION_ID         BIGINT,
    @P_DEVICE_ID              BIGINT,
    @P_CLIENT_ID              BIGINT,
    @P_ATTEMPT_NUMBER         INT,
    @P_STEP_NUMBER            INT,
    @P_STEP_OUTCOME_CODE      VARCHAR(33),
    @P_SCREEN_TEXT            NVARCHAR(2001),
    @P_DEVICE_REPORTED_AT     DATETIME2(3),
    @P_MESSAGE_TEMPLATE_ID    BIGINT,
    @P_SCREEN_VERDICT_CODE    VARCHAR(33),
    @P_DECISION               VARCHAR(16),
    @P_IS_RETRYABLE           BIT,
    @P_IS_PROVIDER_ANSWER     BIT,
    @P_FAILURE_REASON_CODE    VARCHAR(33),
    @P_FAILURE_DETAIL         NVARCHAR(501),
    @P_RECIPIENT_NAME         NVARCHAR(129),
    @P_PROVIDER_REFERENCE     NVARCHAR(101),
    @P_TRACE_ID               VARCHAR(65),
    @O_REASON                 VARCHAR(32)   = NULL OUTPUT,
    @O_TRANSACTION_STATUS     VARCHAR(32)   = NULL OUTPUT,
    @O_EXPECTED_STEP_NUMBER   INT           = NULL OUTPUT,
    @O_SCREEN_VERDICT         VARCHAR(32)   = NULL OUTPUT,
    @O_NEXT_STEP_NUMBER       INT           = NULL OUTPUT,
    @O_STATUS_CODE            NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE         NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    IF @@TRANCOUNT = 0 AND (@@OPTIONS & 2) = 0
    BEGIN
        SET @O_STATUS_CODE = '400';
        SET @O_STATUS_MESSAGE = 'RECORD_STEP_RESULT runs inside the caller''s transaction (callback bodies are stored in it)';
        RETURN;
    END;
    BEGIN TRY
        DECLARE @now DATETIME2(3) = SYSUTCDATETIME();
        SET @O_REASON = NULL;
        SET @O_TRANSACTION_STATUS = NULL;
        SET @O_EXPECTED_STEP_NUMBER = NULL;
        SET @O_SCREEN_VERDICT = NULL;
        SET @O_NEXT_STEP_NUMBER = NULL;
        DECLARE @status VARCHAR(32), @type VARCHAR(32), @deviceId BIGINT, @attemptCount INT, @maxAttempts INT,
                @commitHandedAt DATETIME2(3), @flowId BIGINT;

        -- the job's row first, always (deadlock-free order: transaction row, then steps)
        SELECT @status = transactionStatusCode, @type = transactionTypeCode, @deviceId = deviceId,
               @attemptCount = attemptCount, @maxAttempts = maxAttempts, @commitHandedAt = commitHandedAt,
               @flowId = ussdFlowId
        FROM sny.gatewayTransaction WITH (UPDLOCK, ROWLOCK)
        WHERE id = @P_TRANSACTION_ID
          AND clientId = @P_CLIENT_ID;

        IF @status IS NULL OR @deviceId IS NULL OR @deviceId <> @P_DEVICE_ID
        BEGIN
            SET @O_REASON = 'NOT_FOUND';
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = 'Not this phone''s job';
            RETURN;
        END;
        SET @O_TRANSACTION_STATUS = @status;

        -- an exact repeat of an accepted report: the same answer again, nothing changes
        DECLARE @storedStatus VARCHAR(32), @storedOutcome VARCHAR(32), @storedScreen NVARCHAR(2000),
                @storedVerdict VARCHAR(32), @storedStepType VARCHAR(32);
        SELECT @storedStatus = stepStatusCode, @storedOutcome = stepOutcomeCode, @storedScreen = screenText,
               @storedVerdict = screenVerdictCode, @storedStepType = stepTypeCode
        FROM sny.transactionStep
        WHERE gatewayTransactionId = @P_TRANSACTION_ID
          AND attemptNumber = @P_ATTEMPT_NUMBER
          AND stepNumber = @P_STEP_NUMBER;

        IF @storedStatus IN ('DONE', 'FAILED')
           AND @storedOutcome = CAST(@P_STEP_OUTCOME_CODE AS VARCHAR(32))
           AND ((@storedScreen IS NULL AND @P_SCREEN_TEXT IS NULL)
                OR (@storedScreen = @P_SCREEN_TEXT COLLATE Latin1_General_BIN2
                    AND DATALENGTH(@storedScreen) = DATALENGTH(@P_SCREEN_TEXT)))
        BEGIN
            SET @O_REASON = 'REPEAT';
            SET @O_SCREEN_VERDICT = @storedVerdict;
            IF @storedStatus = 'DONE' AND @storedStepType NOT IN ('READ_RESULT', 'READ_AND_CANCEL')
                SET @O_NEXT_STEP_NUMBER = @P_STEP_NUMBER + 1;
            SET @O_STATUS_CODE = '200';
            SET @O_STATUS_MESSAGE = 'OK';
            RETURN;
        END;

        IF @status <> 'IN_PROGRESS' OR @P_ATTEMPT_NUMBER <> @attemptCount
        BEGIN
            SET @O_REASON = 'NOT_RUNNING';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'This job is no longer running';
            RETURN;
        END;

        SELECT @O_EXPECTED_STEP_NUMBER = MIN(stepNumber)
        FROM sny.transactionStep
        WHERE gatewayTransactionId = @P_TRANSACTION_ID
          AND attemptNumber = @attemptCount
          AND stepStatusCode = 'PENDING';
        IF @O_EXPECTED_STEP_NUMBER IS NULL OR @P_STEP_NUMBER <> @O_EXPECTED_STEP_NUMBER
        BEGIN
            SET @O_REASON = 'OUT_OF_ORDER';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'Step out of order';
            RETURN;
        END;
        IF @P_DECISION NOT IN ('CONTINUE', 'SUCCESS', 'END')
        BEGIN
            SET @O_STATUS_CODE = '400';
            SET @O_STATUS_MESSAGE = CONCAT('Unknown decision ', @P_DECISION);
            RETURN;
        END;

        UPDATE sny.transactionStep
        SET stepStatusCode = CASE WHEN @P_DECISION = 'END' THEN 'FAILED' ELSE 'DONE' END,
            stepOutcomeCode = @P_STEP_OUTCOME_CODE,
            screenText = @P_SCREEN_TEXT,
            messageTemplateId = @P_MESSAGE_TEMPLATE_ID,
            screenVerdictCode = @P_SCREEN_VERDICT_CODE,
            deviceReportedAt = @P_DEVICE_REPORTED_AT,
            updatedAt = @now
        WHERE gatewayTransactionId = @P_TRANSACTION_ID
          AND attemptNumber = @attemptCount
          AND stepNumber = @P_STEP_NUMBER;

        DECLARE @newStatus VARCHAR(32) = @status;

        IF @P_DECISION = 'CONTINUE'
        BEGIN
            DECLARE @nextIsCommitStep BIT = 0;
            SELECT @nextIsCommitStep = isCommitStep
            FROM sny.transactionStep
            WHERE gatewayTransactionId = @P_TRANSACTION_ID
              AND attemptNumber = @attemptCount
              AND stepNumber = @P_STEP_NUMBER + 1;

            UPDATE sny.gatewayTransaction
            SET lastDeviceActivityAt = @now,
                commitHandedAt = CASE WHEN @nextIsCommitStep = 1 AND commitHandedAt IS NULL THEN @now
                                      ELSE commitHandedAt END,
                updatedAt = @now,
                rowVersion = rowVersion + 1
            WHERE id = @P_TRANSACTION_ID
              AND transactionStatusCode = 'IN_PROGRESS';
            SET @O_NEXT_STEP_NUMBER = @P_STEP_NUMBER + 1;
        END;

        IF @P_DECISION = 'SUCCESS'
        BEGIN
            DECLARE @requiresSmsConfirmation BIT = 0;
            SELECT @requiresSmsConfirmation = requiresSmsConfirmation FROM sny.ussdFlow WHERE id = @flowId;
            SET @newStatus = CASE WHEN @type = 'PAYOUT' AND @requiresSmsConfirmation = 1 THEN 'AWAITING_CONFIRMATION'
                                  ELSE 'COMPLETED' END;

            UPDATE sny.gatewayTransaction
            SET transactionStatusCode = @newStatus,
                recipientName = COALESCE(@P_RECIPIENT_NAME, recipientName),
                providerReference = COALESCE(@P_PROVIDER_REFERENCE, providerReference),
                failureReasonCode = NULL,
                failureDetail = NULL,
                lastDeviceActivityAt = @now,
                completedAt = CASE WHEN @newStatus = 'COMPLETED' THEN @now END,
                updatedAt = @now,
                rowVersion = rowVersion + 1
            WHERE id = @P_TRANSACTION_ID
              AND transactionStatusCode = 'IN_PROGRESS';
        END;

        IF @P_DECISION = 'END'
        BEGIN
            DECLARE @failureReasonCode VARCHAR(32);
            SELECT @newStatus = endState, @failureReasonCode = failureReasonCode
            FROM sny.JOB_END_STATE(@type, @commitHandedAt, @attemptCount, @maxAttempts, @P_IS_RETRYABLE,
                                   @P_IS_PROVIDER_ANSWER, @P_FAILURE_REASON_CODE);

            UPDATE sny.gatewayTransaction
            SET transactionStatusCode = @newStatus,
                failureReasonCode = @failureReasonCode,
                failureDetail = CASE WHEN @newStatus = 'QUEUED' THEN NULL ELSE @P_FAILURE_DETAIL END,
                lastDeviceActivityAt = @now,
                completedAt = CASE WHEN @newStatus = 'FAILED' THEN @now END,
                updatedAt = @now,
                rowVersion = rowVersion + 1
            WHERE id = @P_TRANSACTION_ID
              AND transactionStatusCode = 'IN_PROGRESS';
        END;

        IF @P_DECISION <> 'CONTINUE'
            UPDATE sny.transactionStep
            SET stepStatusCode = 'SKIPPED',
                updatedAt = @now
            WHERE gatewayTransactionId = @P_TRANSACTION_ID
              AND attemptNumber = @attemptCount
              AND stepStatusCode = 'PENDING';

        SET @O_TRANSACTION_STATUS = @newStatus;
        SET @O_SCREEN_VERDICT = @P_SCREEN_VERDICT_CODE;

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

-- U-DEV.07: the phone gives a running job up. The job ends by sny.JOB_END_STATE as a retryable end without a
-- provider answer: QUEUED again (or FAILED on the last attempt) before the commit step was handed out, MANUAL_REVIEW
-- after. A job that already ended, or an attempt that is not the current one, is answered with its status and left
-- alone (@O_IS_CHANGED = 0). 'NOT_FOUND' when it is not this phone's job. Marks the phone seen. RS1 the callbacks of
-- a final state.
CREATE OR ALTER PROCEDURE sny.ABORT_JOB
    @P_TRANSACTION_ID         BIGINT,
    @P_DEVICE_ID              BIGINT,
    @P_CLIENT_ID              BIGINT,
    @P_ATTEMPT_NUMBER         INT,
    @P_FAILURE_DETAIL         NVARCHAR(501),
    @P_TRACE_ID               VARCHAR(65),
    @O_REASON                 VARCHAR(32)   = NULL OUTPUT,
    @O_TRANSACTION_STATUS     VARCHAR(32)   = NULL OUTPUT,
    @O_IS_CHANGED             BIT           = NULL OUTPUT,
    @O_STATUS_CODE            NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE         NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    IF @@TRANCOUNT = 0 AND (@@OPTIONS & 2) = 0
    BEGIN
        SET @O_STATUS_CODE = '400';
        SET @O_STATUS_MESSAGE = 'ABORT_JOB runs inside the caller''s transaction (callback bodies are stored in it)';
        RETURN;
    END;
    BEGIN TRY
        DECLARE @now DATETIME2(3) = SYSUTCDATETIME();
        SET @O_IS_CHANGED = 0;
        SET @O_REASON = NULL;
        SET @O_TRANSACTION_STATUS = NULL;

        -- the phone's row before the job's row, the order of CLAIM_NEXT_JOB
        UPDATE sny.device
        SET lastSeenAt = @now
        WHERE id = @P_DEVICE_ID
          AND clientId = @P_CLIENT_ID;

        DECLARE @status VARCHAR(32), @type VARCHAR(32), @deviceId BIGINT, @attemptCount INT, @maxAttempts INT,
                @commitHandedAt DATETIME2(3);
        SELECT @status = transactionStatusCode, @type = transactionTypeCode, @deviceId = deviceId,
               @attemptCount = attemptCount, @maxAttempts = maxAttempts, @commitHandedAt = commitHandedAt
        FROM sny.gatewayTransaction WITH (UPDLOCK, ROWLOCK)
        WHERE id = @P_TRANSACTION_ID
          AND clientId = @P_CLIENT_ID;

        IF @status IS NULL OR @deviceId IS NULL OR @deviceId <> @P_DEVICE_ID
        BEGIN
            SET @O_REASON = 'NOT_FOUND';
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = 'Not this phone''s job';
            RETURN;
        END;
        SET @O_TRANSACTION_STATUS = @status;
        IF @status <> 'IN_PROGRESS' OR @P_ATTEMPT_NUMBER <> @attemptCount
        BEGIN
            SET @O_STATUS_CODE = '200';
            SET @O_STATUS_MESSAGE = 'OK';
            RETURN;
        END;

        DECLARE @newStatus VARCHAR(32), @failureReasonCode VARCHAR(32);
        SELECT @newStatus = endState, @failureReasonCode = failureReasonCode
        FROM sny.JOB_END_STATE(@type, @commitHandedAt, @attemptCount, @maxAttempts, 1, 0, 'OTHER');

        UPDATE sny.gatewayTransaction
        SET transactionStatusCode = @newStatus,
            failureReasonCode = @failureReasonCode,
            failureDetail = CASE WHEN @newStatus = 'QUEUED' THEN NULL ELSE @P_FAILURE_DETAIL END,
            lastDeviceActivityAt = @now,
            completedAt = CASE WHEN @newStatus = 'FAILED' THEN @now END,
            updatedAt = @now,
            rowVersion = rowVersion + 1
        WHERE id = @P_TRANSACTION_ID
          AND transactionStatusCode = 'IN_PROGRESS';

        UPDATE sny.transactionStep
        SET stepStatusCode = 'SKIPPED',
            updatedAt = @now
        WHERE gatewayTransactionId = @P_TRANSACTION_ID
          AND attemptNumber = @attemptCount
          AND stepStatusCode = 'PENDING';

        SET @O_TRANSACTION_STATUS = @newStatus;
        SET @O_IS_CHANGED = 1;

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
