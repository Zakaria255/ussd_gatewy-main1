-- V1201: providers, the providers a client may use, USSD flows with their steps, and message templates
-- Seeds in V1251…V1253. Every row is edited through /admin/**
-- (updatedBy = the signed-in portal user, rowVersion for optimistic concurrency) and none is ever deleted: history refers
-- to them, so they are switched off instead.
-- ussdFlow has a filtered unique index: procedures that write it are created with QUOTED_IDENTIFIER ON (Flyway does).

CREATE TABLE sny.provider (
    id                  BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_provider PRIMARY KEY,
    code                VARCHAR(32)    NOT NULL,
    name                NVARCHAR(100)  NOT NULL,
    currencyCode        VARCHAR(10)    NOT NULL,
    smsSenderIds        NVARCHAR(200)  NOT NULL,
    phoneCountryPrefix  VARCHAR(8)     NOT NULL,
    localNumberLength   TINYINT        NOT NULL,
    amountDecimals      TINYINT        NOT NULL CONSTRAINT DF_provider_amountDecimals DEFAULT 2,
    payinDialTemplate   NVARCHAR(200)  NULL,
    payinInstructions   NVARCHAR(1000) NULL,
    isActive            BIT            NOT NULL CONSTRAINT DF_provider_isActive DEFAULT 1,
    createdAt           DATETIME2(3)   NOT NULL CONSTRAINT DF_provider_createdAt DEFAULT SYSUTCDATETIME(),
    createdBy           NVARCHAR(128)  NULL,
    updatedAt           DATETIME2(3)   NOT NULL CONSTRAINT DF_provider_updatedAt DEFAULT SYSUTCDATETIME(),
    updatedBy           NVARCHAR(128)  NULL,
    rowVersion          INT            NOT NULL CONSTRAINT DF_provider_rowVersion DEFAULT 1,
    CONSTRAINT UQ_provider_code UNIQUE (code),
    CONSTRAINT CK_provider_code CHECK (LEN(code) > 0 AND code COLLATE Latin1_General_BIN NOT LIKE '%[^A-Z0-9_]%'),
    CONSTRAINT CK_provider_phoneCountryPrefix
        CHECK (LEN(phoneCountryPrefix) > 0 AND phoneCountryPrefix NOT LIKE '%[^0-9]%'),
    CONSTRAINT CK_provider_localNumberLength CHECK (localNumberLength BETWEEN 4 AND 15),
    CONSTRAINT CK_provider_amountDecimals CHECK (amountDecimals BETWEEN 0 AND 8)
);

-- Which providers a client may use, per direction, and within which amounts (NULL = no limit).
CREATE TABLE sny.clientProvider (
    clientId            BIGINT         NOT NULL CONSTRAINT FK_clientProvider_clientId REFERENCES sny.client (id),
    providerId          BIGINT         NOT NULL CONSTRAINT FK_clientProvider_providerId REFERENCES sny.provider (id),
    isPayoutEnabled     BIT            NOT NULL CONSTRAINT DF_clientProvider_isPayoutEnabled DEFAULT 0,
    isPayinEnabled      BIT            NOT NULL CONSTRAINT DF_clientProvider_isPayinEnabled DEFAULT 0,
    isNameCheckEnabled  BIT            NOT NULL CONSTRAINT DF_clientProvider_isNameCheckEnabled DEFAULT 0,
    minAmount           DECIMAL(28,8)  NULL,
    maxAmount           DECIMAL(28,8)  NULL,
    createdAt           DATETIME2(3)   NOT NULL CONSTRAINT DF_clientProvider_createdAt DEFAULT SYSUTCDATETIME(),
    updatedAt           DATETIME2(3)   NOT NULL CONSTRAINT DF_clientProvider_updatedAt DEFAULT SYSUTCDATETIME(),
    updatedBy           NVARCHAR(128)  NULL,
    rowVersion          INT            NOT NULL CONSTRAINT DF_clientProvider_rowVersion DEFAULT 1,
    CONSTRAINT PK_clientProvider PRIMARY KEY (clientId, providerId),
    CONSTRAINT CK_clientProvider_amounts CHECK ((minAmount IS NULL OR minAmount >= 0)
        AND (maxAmount IS NULL OR maxAmount > 0)
        AND (minAmount IS NULL OR maxAmount IS NULL OR minAmount <= maxAmount))
);
CREATE INDEX IX_clientProvider_providerId ON sny.clientProvider (providerId);

CREATE TABLE sny.ussdFlow (
    id                       BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_ussdFlow PRIMARY KEY,
    providerId               BIGINT         NOT NULL CONSTRAINT FK_ussdFlow_providerId REFERENCES sny.provider (id),
    flowTypeCode             VARCHAR(32)    NOT NULL CONSTRAINT FK_ussdFlow_flowTypeCode REFERENCES sny.flowType (code),
    code                     VARCHAR(48)    NOT NULL,
    name                     NVARCHAR(100)  NOT NULL,
    requiresSmsConfirmation  BIT            NOT NULL CONSTRAINT DF_ussdFlow_requiresSmsConfirmation DEFAULT 0,
    isDefault                BIT            NOT NULL CONSTRAINT DF_ussdFlow_isDefault DEFAULT 0,
    isActive                 BIT            NOT NULL CONSTRAINT DF_ussdFlow_isActive DEFAULT 1,
    createdAt                DATETIME2(3)   NOT NULL CONSTRAINT DF_ussdFlow_createdAt DEFAULT SYSUTCDATETIME(),
    createdBy                NVARCHAR(128)  NULL,
    updatedAt                DATETIME2(3)   NOT NULL CONSTRAINT DF_ussdFlow_updatedAt DEFAULT SYSUTCDATETIME(),
    updatedBy                NVARCHAR(128)  NULL,
    rowVersion               INT            NOT NULL CONSTRAINT DF_ussdFlow_rowVersion DEFAULT 1,
    CONSTRAINT UQ_ussdFlow_provider_code UNIQUE (providerId, code),
    CONSTRAINT CK_ussdFlow_code CHECK (LEN(code) > 0 AND code COLLATE Latin1_General_BIN NOT LIKE '%[^A-Z0-9_]%'),
    -- only a pay-out moves money, so only a pay-out can wait for the provider's "sent" SMS
    CONSTRAINT CK_ussdFlow_requiresSmsConfirmation CHECK (flowTypeCode = 'PAYOUT' OR requiresSmsConfirmation = 0)
);
-- exactly one flow is used per provider and type (contract U-ADM.26)
CREATE UNIQUE INDEX UQ_ussdFlow_default ON sny.ussdFlow (providerId, flowTypeCode) WHERE isDefault = 1 AND isActive = 1;

CREATE TABLE sny.ussdFlowStep (
    id                  BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_ussdFlowStep PRIMARY KEY,
    ussdFlowId          BIGINT         NOT NULL CONSTRAINT FK_ussdFlowStep_ussdFlowId
                                           REFERENCES sny.ussdFlow (id) ON DELETE CASCADE,
    stepNumber          INT            NOT NULL,
    stepTypeCode        VARCHAR(32)    NOT NULL CONSTRAINT FK_ussdFlowStep_stepTypeCode REFERENCES sny.stepType (code),
    inputTemplate       NVARCHAR(200)  NULL,
    expectedScreenText  NVARCHAR(200)  NULL,
    isCommitStep        BIT            NOT NULL CONSTRAINT DF_ussdFlowStep_isCommitStep DEFAULT 0,
    createdAt           DATETIME2(3)   NOT NULL CONSTRAINT DF_ussdFlowStep_createdAt DEFAULT SYSUTCDATETIME(),
    CONSTRAINT UQ_ussdFlowStep_flow_number UNIQUE (ussdFlowId, stepNumber),
    CONSTRAINT CK_ussdFlowStep_stepNumber CHECK (stepNumber >= 1)
);

-- What a text from a provider means. The message type must belong to the channel (FK on the pair).
CREATE TABLE sny.messageTemplate (
    id                  BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_messageTemplate PRIMARY KEY,
    providerId          BIGINT         NOT NULL CONSTRAINT FK_messageTemplate_providerId REFERENCES sny.provider (id),
    messageChannelCode  VARCHAR(32)    NOT NULL CONSTRAINT FK_messageTemplate_messageChannelCode
                                           REFERENCES sny.messageChannel (code),
    messageTypeCode     VARCHAR(32)    NOT NULL,
    code                VARCHAR(64)    NOT NULL,
    name                NVARCHAR(100)  NOT NULL,
    senderId            VARCHAR(32)    NULL,
    flowTypeCode        VARCHAR(32)    NULL CONSTRAINT FK_messageTemplate_flowTypeCode REFERENCES sny.flowType (code),
    matchText           NVARCHAR(200)  NULL,
    regexPattern        NVARCHAR(1000) NULL,
    failureReasonCode   VARCHAR(32)    NULL CONSTRAINT FK_messageTemplate_failureReasonCode
                                           REFERENCES sny.failureReason (code),
    isRetryable         BIT            NOT NULL CONSTRAINT DF_messageTemplate_isRetryable DEFAULT 0,
    priority            INT            NOT NULL CONSTRAINT DF_messageTemplate_priority DEFAULT 100,
    isActive            BIT            NOT NULL CONSTRAINT DF_messageTemplate_isActive DEFAULT 1,
    createdAt           DATETIME2(3)   NOT NULL CONSTRAINT DF_messageTemplate_createdAt DEFAULT SYSUTCDATETIME(),
    createdBy           NVARCHAR(128)  NULL,
    updatedAt           DATETIME2(3)   NOT NULL CONSTRAINT DF_messageTemplate_updatedAt DEFAULT SYSUTCDATETIME(),
    updatedBy           NVARCHAR(128)  NULL,
    rowVersion          INT            NOT NULL CONSTRAINT DF_messageTemplate_rowVersion DEFAULT 1,
    CONSTRAINT UQ_messageTemplate_provider_code UNIQUE (providerId, code),
    CONSTRAINT FK_messageTemplate_messageType FOREIGN KEY (messageTypeCode, messageChannelCode)
        REFERENCES sny.messageType (code, messageChannelCode),
    CONSTRAINT CK_messageTemplate_code
        CHECK (LEN(code) > 0 AND code COLLATE Latin1_General_BIN NOT LIKE '%[^A-Z0-9_]%'),
    CONSTRAINT CK_messageTemplate_matchOrPattern CHECK (matchText IS NOT NULL OR regexPattern IS NOT NULL),
    CONSTRAINT CK_messageTemplate_senderId CHECK (senderId IS NULL OR messageChannelCode = 'SMS'),
    CONSTRAINT CK_messageTemplate_flowTypeCode CHECK (flowTypeCode IS NULL OR messageChannelCode = 'USSD'),
    CONSTRAINT CK_messageTemplate_failureReasonCode CHECK (failureReasonCode IS NULL OR messageTypeCode = 'FAILURE')
);
CREATE INDEX IX_messageTemplate_provider_channel ON sny.messageTemplate (providerId, messageChannelCode, isActive, priority);
