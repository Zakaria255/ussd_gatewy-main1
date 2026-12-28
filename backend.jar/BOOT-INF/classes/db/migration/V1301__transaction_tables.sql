-- V1301: transactions, the steps a phone ran and the callback outbox. Every status move is a conditional update inside a sny procedure.
-- * gatewayTransaction: one pay-out, pay-in or name check. clientReference is the client's idempotency key; requestHash
--   tells a replay from a conflicting reuse. maxAttempts is the claim limit of its type at creation.
--   commitHandedAt is set once, when a phone is told to run the commit step, and never cleared: a row with it is never
--   QUEUED again (CK_gatewayTransaction_neverRequeuedAfterCommit). A name check never needs a person.
-- * transactionStep: what a phone was told to do in one attempt (copied from the flow at claim time) and what
--   it saw. A PIN step stores the text {PIN}, never the PIN.
-- * callbackDelivery: one row per final state, written in the database transaction that made the state final;
--   the body is built once and sent unchanged on every attempt. traceId is the trace of the request or job that ended
--   the transaction (the X-Trace-Id header).
-- Filtered indexes: procedures that write these tables are created with QUOTED_IDENTIFIER ON (Flyway does); by hand use
-- sqlcmd -I.

CREATE TABLE sny.gatewayTransaction (
    id                     BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_gatewayTransaction PRIMARY KEY,
    transactionReference   AS CAST('UGT-' + RIGHT('0000000000' + CAST(id AS VARCHAR(20)), 10) AS VARCHAR(20)) PERSISTED,
    clientId               BIGINT         NOT NULL CONSTRAINT FK_gatewayTransaction_clientId REFERENCES sny.client (id),
    clientReference        VARCHAR(100)   NOT NULL,
    requestHash            CHAR(64)       NOT NULL,
    transactionTypeCode    VARCHAR(32)    NOT NULL CONSTRAINT FK_gatewayTransaction_transactionTypeCode
                                              REFERENCES sny.transactionType (code),
    transactionStatusCode  VARCHAR(32)    NOT NULL CONSTRAINT FK_gatewayTransaction_transactionStatusCode
                                              REFERENCES sny.transactionStatus (code),
    providerId             BIGINT         NOT NULL CONSTRAINT FK_gatewayTransaction_providerId REFERENCES sny.provider (id),
    ussdFlowId             BIGINT         NULL CONSTRAINT FK_gatewayTransaction_ussdFlowId REFERENCES sny.ussdFlow (id),
    deviceId               BIGINT         NULL CONSTRAINT FK_gatewayTransaction_deviceId REFERENCES sny.device (id),
    amount                 DECIMAL(28,8)  NULL,
    currencyCode           VARCHAR(10)    NULL,
    customerPhone          VARCHAR(20)    NOT NULL,
    cashierPhone           VARCHAR(20)    NULL,
    dialString             NVARCHAR(200)  NULL,
    recipientName          NVARCHAR(128)  NULL,
    providerReference      NVARCHAR(100)  NULL,
    description            NVARCHAR(300)  NULL,
    attemptCount           INT            NOT NULL CONSTRAINT DF_gatewayTransaction_attemptCount DEFAULT 0,
    maxAttempts            INT            NOT NULL,
    commitHandedAt         DATETIME2(3)   NULL,
    claimedAt              DATETIME2(3)   NULL,
    lastDeviceActivityAt   DATETIME2(3)   NULL,
    failureReasonCode      VARCHAR(32)    NULL CONSTRAINT FK_gatewayTransaction_failureReasonCode
                                              REFERENCES sny.failureReason (code),
    failureDetail          NVARCHAR(500)  NULL,
    expiresAt              DATETIME2(3)   NOT NULL,
    completedAt            DATETIME2(3)   NULL,
    resolvedBy             NVARCHAR(128)  NULL,
    resolutionNote         NVARCHAR(1000) NULL,
    createdAt              DATETIME2(3)   NOT NULL CONSTRAINT DF_gatewayTransaction_createdAt DEFAULT SYSUTCDATETIME(),
    createdBy              NVARCHAR(128)  NULL,
    updatedAt              DATETIME2(3)   NOT NULL CONSTRAINT DF_gatewayTransaction_updatedAt DEFAULT SYSUTCDATETIME(),
    rowVersion             INT            NOT NULL CONSTRAINT DF_gatewayTransaction_rowVersion DEFAULT 1,
    CONSTRAINT UQ_gatewayTransaction_client_reference UNIQUE (clientId, clientReference),
    CONSTRAINT CK_gatewayTransaction_amount CHECK (amount IS NULL OR amount > 0),
    CONSTRAINT CK_gatewayTransaction_attempts CHECK (maxAttempts >= 1 AND attemptCount >= 0),
    -- once a phone was told to run the commit step, the job is never queued again
    CONSTRAINT CK_gatewayTransaction_neverRequeuedAfterCommit
        CHECK (transactionStatusCode <> 'QUEUED' OR commitHandedAt IS NULL),
    -- a name check moves no money, so it is retried or failed, never sent to a person
    CONSTRAINT CK_gatewayTransaction_nameCheckNeverManual
        CHECK (transactionTypeCode <> 'NAME_CHECK' OR transactionStatusCode <> 'MANUAL_REVIEW')
);
CREATE UNIQUE INDEX UQ_gatewayTransaction_reference ON sny.gatewayTransaction (transactionReference);
CREATE INDEX IX_gatewayTransaction_claim
    ON sny.gatewayTransaction (providerId, transactionTypeCode, transactionStatusCode, id) INCLUDE (clientId, expiresAt);
CREATE INDEX IX_gatewayTransaction_device_status ON sny.gatewayTransaction (deviceId, transactionStatusCode);
CREATE INDEX IX_gatewayTransaction_payinMatch ON sny.gatewayTransaction (providerId, deviceId, amount)
    WHERE transactionTypeCode = 'PAYIN' AND transactionStatusCode = 'AWAITING_PAYMENT';
CREATE INDEX IX_gatewayTransaction_payoutMatch ON sny.gatewayTransaction (providerId, deviceId, amount)
    WHERE transactionTypeCode = 'PAYOUT' AND transactionStatusCode IN ('IN_PROGRESS', 'AWAITING_CONFIRMATION', 'MANUAL_REVIEW');
CREATE INDEX IX_gatewayTransaction_status_expiresAt ON sny.gatewayTransaction (transactionStatusCode, expiresAt);
CREATE INDEX IX_gatewayTransaction_client_createdAt ON sny.gatewayTransaction (clientId, createdAt);
CREATE INDEX IX_gatewayTransaction_createdAt ON sny.gatewayTransaction (createdAt);
CREATE UNIQUE INDEX UQ_gatewayTransaction_providerReference
    ON sny.gatewayTransaction (providerId, transactionTypeCode, providerReference) WHERE providerReference IS NOT NULL;

CREATE TABLE sny.transactionStep (
    id                    BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_transactionStep PRIMARY KEY,
    gatewayTransactionId  BIGINT         NOT NULL CONSTRAINT FK_transactionStep_gatewayTransactionId
                                             REFERENCES sny.gatewayTransaction (id),
    attemptNumber         INT            NOT NULL,
    stepNumber            INT            NOT NULL,
    stepTypeCode          VARCHAR(32)    NOT NULL CONSTRAINT FK_transactionStep_stepTypeCode REFERENCES sny.stepType (code),
    inputValue            NVARCHAR(200)  NULL,
    expectedScreenText    NVARCHAR(200)  NULL,
    isCommitStep          BIT            NOT NULL,
    stepStatusCode        VARCHAR(32)    NOT NULL CONSTRAINT FK_transactionStep_stepStatusCode REFERENCES sny.stepStatus (code),
    stepOutcomeCode       VARCHAR(32)    NULL CONSTRAINT FK_transactionStep_stepOutcomeCode REFERENCES sny.stepOutcome (code),
    screenText            NVARCHAR(2000) NULL,
    messageTemplateId     BIGINT         NULL CONSTRAINT FK_transactionStep_messageTemplateId
                                             REFERENCES sny.messageTemplate (id),
    screenVerdictCode     VARCHAR(32)    NULL CONSTRAINT FK_transactionStep_screenVerdictCode
                                             REFERENCES sny.screenVerdict (code),
    deviceReportedAt      DATETIME2(3)   NULL,
    createdAt             DATETIME2(3)   NOT NULL CONSTRAINT DF_transactionStep_createdAt DEFAULT SYSUTCDATETIME(),
    updatedAt             DATETIME2(3)   NOT NULL CONSTRAINT DF_transactionStep_updatedAt DEFAULT SYSUTCDATETIME(),
    CONSTRAINT UQ_transactionStep UNIQUE (gatewayTransactionId, attemptNumber, stepNumber),
    CONSTRAINT CK_transactionStep_numbers CHECK (attemptNumber >= 1 AND stepNumber >= 1)
);

CREATE TABLE sny.callbackDelivery (
    id                     BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_callbackDelivery PRIMARY KEY,
    clientId               BIGINT         NOT NULL CONSTRAINT FK_callbackDelivery_clientId REFERENCES sny.client (id),
    gatewayTransactionId   BIGINT         NOT NULL CONSTRAINT FK_callbackDelivery_gatewayTransactionId
                                              REFERENCES sny.gatewayTransaction (id),
    eventId                CHAR(36)       NOT NULL,
    transactionStatusCode  VARCHAR(32)    NOT NULL CONSTRAINT FK_callbackDelivery_transactionStatusCode
                                              REFERENCES sny.transactionStatus (code),
    payloadJson            NVARCHAR(2000) NULL,
    callbackStatusCode     VARCHAR(32)    NOT NULL CONSTRAINT FK_callbackDelivery_callbackStatusCode
                                              REFERENCES sny.callbackStatus (code),
    attemptCount           INT            NOT NULL CONSTRAINT DF_callbackDelivery_attemptCount DEFAULT 0,
    nextAttemptAt          DATETIME2(3)   NULL,
    claimedBy              VARCHAR(64)    NULL,
    claimedUntil           DATETIME2(3)   NULL,
    lastHttpStatus         INT            NULL,
    lastError              NVARCHAR(500)  NULL,
    deliveredAt            DATETIME2(3)   NULL,
    traceId                VARCHAR(64)    NULL,
    createdAt              DATETIME2(3)   NOT NULL CONSTRAINT DF_callbackDelivery_createdAt DEFAULT SYSUTCDATETIME(),
    updatedAt              DATETIME2(3)   NOT NULL CONSTRAINT DF_callbackDelivery_updatedAt DEFAULT SYSUTCDATETIME(),
    CONSTRAINT UQ_callbackDelivery_eventId UNIQUE (eventId),
    CONSTRAINT UQ_callbackDelivery_transaction_status UNIQUE (gatewayTransactionId, transactionStatusCode)
);
CREATE INDEX IX_callbackDelivery_due ON sny.callbackDelivery (callbackStatusCode, nextAttemptAt);
CREATE INDEX IX_callbackDelivery_client_createdAt ON sny.callbackDelivery (clientId, createdAt);
CREATE INDEX IX_callbackDelivery_createdAt ON sny.callbackDelivery (createdAt);
GO

-- A list of row ids (the transactions a procedure just made final, for sny.QUEUE_CALLBACKS).
CREATE TYPE sny.ID_TVP AS TABLE (
    id  BIGINT NOT NULL PRIMARY KEY
);
GO

-- The resolved steps of a new attempt (JobClaimService). Text columns one longer than their table columns.
CREATE TYPE sny.TRANSACTION_STEP_TVP AS TABLE (
    stepNumber          INT            NOT NULL,
    stepTypeCode        VARCHAR(33)    NOT NULL,
    inputValue          NVARCHAR(201)  NULL,
    expectedScreenText  NVARCHAR(201)  NULL,
    isCommitStep        BIT            NOT NULL
);
GO

-- The callback bodies Java built for the rows sny.QUEUE_CALLBACKS just wrote (CallbackOutbox).
CREATE TYPE sny.CALLBACK_PAYLOAD_TVP AS TABLE (
    callbackId   BIGINT          NOT NULL PRIMARY KEY,
    payloadJson  NVARCHAR(2001)  NOT NULL
);
GO
