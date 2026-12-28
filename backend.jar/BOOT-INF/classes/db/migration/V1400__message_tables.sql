-- V1400: the provider SMS a phone forwards and the pay-in additions. Every status move is a conditional update inside a sny procedure.
-- * gatewayTransaction.payinInstructions: the provider's pay-in instructions as the customer was told them (cashier
--   number, amount and currency filled in at creation), next to the filled dial string.
-- * failure reason NOT_PAID: a pay-in that expired without a matching payment.
-- * inboundMessage: every SMS a phone forwards, stored exactly as received (success criterion 6). The phone may send a
--   message twice: (deviceId, messageHash, deviceReceivedAt) is unique. One provider receipt settles one transaction,
--   even when two phones forward the same SMS: UQ_inboundMessage_reference over the MATCHED rows.
-- * INBOUND_MESSAGE_TVP: one forwarded batch (U-DEV.03), with the hash Java computed (MessageHasher).
-- The lookup sny.messageStatus exists since V1200. Filtered indexes: procedures that write this table are
-- created with QUOTED_IDENTIFIER ON (Flyway does); by hand use sqlcmd -I.

ALTER TABLE sny.gatewayTransaction ADD payinInstructions NVARCHAR(2000) NULL;

INSERT INTO sny.failureReason (code, name, description, sortOrder) VALUES
    ('NOT_PAID', N'Not paid', N'No matching payment arrived before the pay-in expired', 16);

CREATE TABLE sny.inboundMessage (
    id                       BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_inboundMessage PRIMARY KEY,
    clientId                 BIGINT         NOT NULL CONSTRAINT FK_inboundMessage_clientId REFERENCES sny.client (id),
    deviceId                 BIGINT         NOT NULL CONSTRAINT FK_inboundMessage_deviceId REFERENCES sny.device (id),
    providerId               BIGINT         NULL CONSTRAINT FK_inboundMessage_providerId REFERENCES sny.provider (id),
    senderId                 VARCHAR(32)    NOT NULL,
    messageText              NVARCHAR(2000) NOT NULL,
    messageHash              CHAR(64)       NOT NULL,
    deviceReceivedAt         DATETIME2(3)   NOT NULL,
    messageStatusCode        VARCHAR(32)    NOT NULL CONSTRAINT FK_inboundMessage_messageStatusCode
                                                REFERENCES sny.messageStatus (code),
    messageTemplateId        BIGINT         NULL CONSTRAINT FK_inboundMessage_messageTemplateId
                                                REFERENCES sny.messageTemplate (id),
    messageTypeCode          VARCHAR(32)    NULL CONSTRAINT FK_inboundMessage_messageTypeCode
                                                REFERENCES sny.messageType (code),
    parsedAmount             DECIMAL(28,8)  NULL,
    parsedPayerPhone         VARCHAR(20)    NULL,
    parsedReceiverPhone      VARCHAR(20)    NULL,
    parsedProviderReference  NVARCHAR(100)  NULL,
    parsedTransactionTime    NVARCHAR(64)   NULL,
    parsedBalance            DECIMAL(28,8)  NULL,
    gatewayTransactionId     BIGINT         NULL CONSTRAINT FK_inboundMessage_gatewayTransactionId
                                                REFERENCES sny.gatewayTransaction (id),
    processAttempts          INT            NOT NULL CONSTRAINT DF_inboundMessage_processAttempts DEFAULT 0,
    reviewedBy               NVARCHAR(128)  NULL,
    reviewNote               NVARCHAR(1000) NULL,
    createdAt                DATETIME2(3)   NOT NULL CONSTRAINT DF_inboundMessage_createdAt DEFAULT SYSUTCDATETIME(),
    updatedAt                DATETIME2(3)   NOT NULL CONSTRAINT DF_inboundMessage_updatedAt DEFAULT SYSUTCDATETIME(),
    CONSTRAINT UQ_inboundMessage_device_hash_time UNIQUE (deviceId, messageHash, deviceReceivedAt),
    CONSTRAINT CK_inboundMessage_processAttempts CHECK (processAttempts >= 0),
    -- a stored message names its provider, unless the phone does not listen for the sender (REJECTED)
    CONSTRAINT CK_inboundMessage_provider CHECK (providerId IS NOT NULL OR messageStatusCode = 'REJECTED'),
    -- MATCHED means: this message settled that transaction
    CONSTRAINT CK_inboundMessage_matched CHECK (messageStatusCode <> 'MATCHED' OR gatewayTransactionId IS NOT NULL)
);
CREATE UNIQUE INDEX UQ_inboundMessage_reference
    ON sny.inboundMessage (providerId, messageTypeCode, parsedProviderReference)
    WHERE parsedProviderReference IS NOT NULL AND messageStatusCode = 'MATCHED';
CREATE INDEX IX_inboundMessage_status_createdAt ON sny.inboundMessage (messageStatusCode, createdAt);
CREATE INDEX IX_inboundMessage_createdAt ON sny.inboundMessage (createdAt);
CREATE INDEX IX_inboundMessage_client_createdAt ON sny.inboundMessage (clientId, createdAt);
CREATE INDEX IX_inboundMessage_gatewayTransactionId ON sny.inboundMessage (gatewayTransactionId)
    WHERE gatewayTransactionId IS NOT NULL;
GO

-- One forwarded batch (U-DEV.03). Text columns one longer than their table columns.
CREATE TYPE sny.INBOUND_MESSAGE_TVP AS TABLE (
    messageIndex      INT             NOT NULL PRIMARY KEY,
    senderId          VARCHAR(33)     NOT NULL,
    messageText       NVARCHAR(2001)  NOT NULL,
    messageHash       CHAR(64)        NOT NULL,
    deviceReceivedAt  DATETIME2(3)    NOT NULL
);
GO
