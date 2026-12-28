-- V1200: the lookup tables of the setup data and, so that U-ADM.27 answers every lookup,
-- the lookups of the transaction, callback and message tables. Same shape as sny.userType; each table is mirrored by a Java enum and
-- EnumSeedTest compares them.

CREATE TABLE sny.flowType (
    code         VARCHAR(32)   NOT NULL CONSTRAINT PK_flowType PRIMARY KEY,
    name         NVARCHAR(100) NOT NULL,
    description  NVARCHAR(500) NULL,
    sortOrder    INT           NOT NULL CONSTRAINT DF_flowType_sortOrder DEFAULT 0,
    isActive     BIT           NOT NULL CONSTRAINT DF_flowType_isActive DEFAULT 1,
    createdAt    DATETIME2(3)  NOT NULL CONSTRAINT DF_flowType_createdAt DEFAULT SYSUTCDATETIME()
);
INSERT INTO sny.flowType (code, name, description, sortOrder) VALUES
    ('PAYOUT', N'Pay-out', N'Sends money to a customer; has exactly one commit step', 1),
    ('NAME_CHECK', N'Name check', N'Reads the name the provider shows for a number and cancels; moves no money', 2);

CREATE TABLE sny.stepType (
    code         VARCHAR(32)   NOT NULL CONSTRAINT PK_stepType PRIMARY KEY,
    name         NVARCHAR(100) NOT NULL,
    description  NVARCHAR(500) NULL,
    sortOrder    INT           NOT NULL CONSTRAINT DF_stepType_sortOrder DEFAULT 0,
    isActive     BIT           NOT NULL CONSTRAINT DF_stepType_isActive DEFAULT 1,
    createdAt    DATETIME2(3)  NOT NULL CONSTRAINT DF_stepType_createdAt DEFAULT SYSUTCDATETIME()
);
INSERT INTO sny.stepType (code, name, description, sortOrder) VALUES
    ('DIAL', N'Dial', N'Dials the code and waits for the first screen', 1),
    ('INPUT', N'Input', N'Types a value into the open dialog, sends it and waits for the next screen', 2),
    ('INPUT_PIN', N'Input PIN', N'Types the phone''s PIN ({PIN}) into the open dialog', 3),
    ('READ_RESULT', N'Read result', N'Sends nothing; the last screen is the result', 4),
    ('READ_AND_CANCEL', N'Read and cancel', N'Sends nothing, reports the screen, then cancels the dialog', 5);

CREATE TABLE sny.messageChannel (
    code         VARCHAR(32)   NOT NULL CONSTRAINT PK_messageChannel PRIMARY KEY,
    name         NVARCHAR(100) NOT NULL,
    description  NVARCHAR(500) NULL,
    sortOrder    INT           NOT NULL CONSTRAINT DF_messageChannel_sortOrder DEFAULT 0,
    isActive     BIT           NOT NULL CONSTRAINT DF_messageChannel_isActive DEFAULT 1,
    createdAt    DATETIME2(3)  NOT NULL CONSTRAINT DF_messageChannel_createdAt DEFAULT SYSUTCDATETIME()
);
INSERT INTO sny.messageChannel (code, name, description, sortOrder) VALUES
    ('SMS', N'SMS', N'A text message a cashier phone received from the provider', 1),
    ('USSD', N'USSD screen', N'The text of a USSD screen a cashier phone saw', 2);

-- Each message type belongs to one channel; the pair is unique so sny.messageTemplate can point at it (V1201).
CREATE TABLE sny.messageType (
    code                VARCHAR(32)   NOT NULL CONSTRAINT PK_messageType PRIMARY KEY,
    name                NVARCHAR(100) NOT NULL,
    description         NVARCHAR(500) NULL,
    messageChannelCode  VARCHAR(32)   NOT NULL CONSTRAINT FK_messageType_messageChannelCode
                                          REFERENCES sny.messageChannel (code),
    sortOrder           INT           NOT NULL CONSTRAINT DF_messageType_sortOrder DEFAULT 0,
    isActive            BIT           NOT NULL CONSTRAINT DF_messageType_isActive DEFAULT 1,
    createdAt           DATETIME2(3)  NOT NULL CONSTRAINT DF_messageType_createdAt DEFAULT SYSUTCDATETIME(),
    CONSTRAINT UQ_messageType_code_channel UNIQUE (code, messageChannelCode)
);
INSERT INTO sny.messageType (code, name, description, messageChannelCode, sortOrder) VALUES
    ('PAYIN_RECEIVED', N'Pay-in received', N'The phone''s wallet received money', 'SMS', 1),
    ('PAYOUT_SENT', N'Pay-out sent', N'The phone''s wallet sent money', 'SMS', 2),
    ('IGNORED', N'Ignored', N'A notice that settles nothing (balance, advertisement)', 'SMS', 3),
    ('PROMPT', N'Prompt', N'A screen that asks for the next input', 'USSD', 4),
    ('SUCCESS', N'Success', N'The provider confirmed the transfer', 'USSD', 5),
    ('FAILURE', N'Failure', N'The provider refused or failed the transfer', 'USSD', 6),
    ('NAME_FOUND', N'Name found', N'The provider showed the name of the number checked', 'USSD', 7);

CREATE TABLE sny.failureReason (
    code         VARCHAR(32)   NOT NULL CONSTRAINT PK_failureReason PRIMARY KEY,
    name         NVARCHAR(100) NOT NULL,
    description  NVARCHAR(500) NULL,
    sortOrder    INT           NOT NULL CONSTRAINT DF_failureReason_sortOrder DEFAULT 0,
    isActive     BIT           NOT NULL CONSTRAINT DF_failureReason_isActive DEFAULT 1,
    createdAt    DATETIME2(3)  NOT NULL CONSTRAINT DF_failureReason_createdAt DEFAULT SYSUTCDATETIME()
);
INSERT INTO sny.failureReason (code, name, description, sortOrder) VALUES
    ('INSUFFICIENT_BALANCE', N'Insufficient balance', N'The cashier wallet has not enough money', 1),
    ('WRONG_PIN', N'Wrong PIN', N'The provider refused the phone''s PIN', 2),
    ('INVALID_RECIPIENT', N'Invalid recipient', N'The provider does not know the number', 3),
    ('LIMIT_EXCEEDED', N'Limit exceeded', N'A provider limit was reached', 4),
    ('PROVIDER_ERROR', N'Provider error', N'The provider answered with an error', 5),
    ('UNEXPECTED_SCREEN', N'Unexpected screen', N'A screen did not contain the expected text', 6),
    ('NO_SCREEN', N'No screen', N'The phone saw no screen within its timeout', 7),
    ('DIAL_FAILED', N'Dial failed', N'The phone could not dial the code', 8),
    ('NOT_CLAIMED', N'Not claimed', N'No phone took the job before it expired', 9),
    ('DEVICE_SILENT', N'Phone silent', N'The phone stopped reporting during the job', 10),
    ('CONFIRMATION_TIMEOUT', N'No confirmation', N'The provider''s confirmation SMS did not arrive in time', 11),
    ('ATTEMPTS_EXHAUSTED', N'Attempts exhausted', N'Every allowed attempt failed', 12),
    ('CANCELLED', N'Cancelled', N'Cancelled by the client or an operator', 13),
    ('OPERATOR_DECISION', N'Operator decision', N'An operator decided the outcome', 14),
    ('OTHER', N'Other', N'Any other reason; the detail says more', 15);

-- The lookups of the transactions and messages, created here for U-ADM.27.
CREATE TABLE sny.transactionType (
    code         VARCHAR(32)   NOT NULL CONSTRAINT PK_transactionType PRIMARY KEY,
    name         NVARCHAR(100) NOT NULL,
    description  NVARCHAR(500) NULL,
    sortOrder    INT           NOT NULL CONSTRAINT DF_transactionType_sortOrder DEFAULT 0,
    isActive     BIT           NOT NULL CONSTRAINT DF_transactionType_isActive DEFAULT 1,
    createdAt    DATETIME2(3)  NOT NULL CONSTRAINT DF_transactionType_createdAt DEFAULT SYSUTCDATETIME()
);
INSERT INTO sny.transactionType (code, name, description, sortOrder) VALUES
    ('PAYOUT', N'Pay-out', N'Money sent to a customer by USSD', 1),
    ('PAYIN', N'Pay-in', N'Money a customer sends to a cashier phone', 2),
    ('NAME_CHECK', N'Name check', N'The name the provider shows for a number', 3);

CREATE TABLE sny.transactionStatus (
    code         VARCHAR(32)   NOT NULL CONSTRAINT PK_transactionStatus PRIMARY KEY,
    name         NVARCHAR(100) NOT NULL,
    description  NVARCHAR(500) NULL,
    isFinal      BIT           NOT NULL,
    sortOrder    INT           NOT NULL CONSTRAINT DF_transactionStatus_sortOrder DEFAULT 0,
    isActive     BIT           NOT NULL CONSTRAINT DF_transactionStatus_isActive DEFAULT 1,
    createdAt    DATETIME2(3)  NOT NULL CONSTRAINT DF_transactionStatus_createdAt DEFAULT SYSUTCDATETIME()
);
INSERT INTO sny.transactionStatus (code, name, description, isFinal, sortOrder) VALUES
    ('QUEUED', N'Queued', N'Waiting for a phone to claim it', 0, 1),
    ('IN_PROGRESS', N'In progress', N'A phone is running it', 0, 2),
    ('AWAITING_CONFIRMATION', N'Awaiting confirmation', N'Waiting for the provider''s confirmation SMS', 0, 3),
    ('AWAITING_PAYMENT', N'Awaiting payment', N'Waiting for the customer''s payment', 0, 4),
    ('MANUAL_REVIEW', N'Manual review', N'An operator must decide', 0, 5),
    ('COMPLETED', N'Completed', N'Done', 1, 6),
    ('FAILED', N'Failed', N'Did not happen', 1, 7),
    ('EXPIRED', N'Expired', N'Ran out of time', 1, 8),
    ('CANCELLED', N'Cancelled', N'Cancelled by the client or an operator', 1, 9);

CREATE TABLE sny.stepOutcome (
    code         VARCHAR(32)   NOT NULL CONSTRAINT PK_stepOutcome PRIMARY KEY,
    name         NVARCHAR(100) NOT NULL,
    description  NVARCHAR(500) NULL,
    sortOrder    INT           NOT NULL CONSTRAINT DF_stepOutcome_sortOrder DEFAULT 0,
    isActive     BIT           NOT NULL CONSTRAINT DF_stepOutcome_isActive DEFAULT 1,
    createdAt    DATETIME2(3)  NOT NULL CONSTRAINT DF_stepOutcome_createdAt DEFAULT SYSUTCDATETIME()
);
INSERT INTO sny.stepOutcome (code, name, description, sortOrder) VALUES
    ('SCREEN', N'Screen', N'The phone saw a screen and sent its text', 1),
    ('NO_SCREEN', N'No screen', N'No screen within the step timeout', 2),
    ('DIAL_FAILED', N'Dial failed', N'The phone could not dial', 3),
    ('SESSION_CLOSED', N'Session closed', N'The USSD session closed before the step ended', 4),
    ('INPUT_REJECTED', N'Input rejected', N'The dialog did not accept the input', 5);

CREATE TABLE sny.screenVerdict (
    code         VARCHAR(32)   NOT NULL CONSTRAINT PK_screenVerdict PRIMARY KEY,
    name         NVARCHAR(100) NOT NULL,
    description  NVARCHAR(500) NULL,
    sortOrder    INT           NOT NULL CONSTRAINT DF_screenVerdict_sortOrder DEFAULT 0,
    isActive     BIT           NOT NULL CONSTRAINT DF_screenVerdict_isActive DEFAULT 1,
    createdAt    DATETIME2(3)  NOT NULL CONSTRAINT DF_screenVerdict_createdAt DEFAULT SYSUTCDATETIME()
);
INSERT INTO sny.screenVerdict (code, name, description, sortOrder) VALUES
    ('PROMPT', N'Prompt', N'A screen asking for the next input', 1),
    ('SUCCESS', N'Success', N'The provider confirmed', 2),
    ('FAILURE', N'Failure', N'The provider refused or failed', 3),
    ('NAME_FOUND', N'Name found', N'The provider showed a name', 4),
    ('UNKNOWN', N'Unknown', N'No template understood the screen', 5),
    ('UNEXPECTED', N'Unexpected', N'The screen did not contain the expected text', 6);

CREATE TABLE sny.callbackStatus (
    code         VARCHAR(32)   NOT NULL CONSTRAINT PK_callbackStatus PRIMARY KEY,
    name         NVARCHAR(100) NOT NULL,
    description  NVARCHAR(500) NULL,
    sortOrder    INT           NOT NULL CONSTRAINT DF_callbackStatus_sortOrder DEFAULT 0,
    isActive     BIT           NOT NULL CONSTRAINT DF_callbackStatus_isActive DEFAULT 1,
    createdAt    DATETIME2(3)  NOT NULL CONSTRAINT DF_callbackStatus_createdAt DEFAULT SYSUTCDATETIME()
);
INSERT INTO sny.callbackStatus (code, name, description, sortOrder) VALUES
    ('PENDING', N'Pending', N'Waiting to be sent or sent again', 1),
    ('DELIVERED', N'Delivered', N'The client answered 2xx', 2),
    ('FAILED', N'Failed', N'Every attempt failed; an operator may send it again', 3),
    ('SKIPPED', N'Skipped', N'The client has no callback URL', 4);

CREATE TABLE sny.messageStatus (
    code         VARCHAR(32)   NOT NULL CONSTRAINT PK_messageStatus PRIMARY KEY,
    name         NVARCHAR(100) NOT NULL,
    description  NVARCHAR(500) NULL,
    isFinal      BIT           NOT NULL,
    needsReview  BIT           NOT NULL,
    sortOrder    INT           NOT NULL CONSTRAINT DF_messageStatus_sortOrder DEFAULT 0,
    isActive     BIT           NOT NULL CONSTRAINT DF_messageStatus_isActive DEFAULT 1,
    createdAt    DATETIME2(3)  NOT NULL CONSTRAINT DF_messageStatus_createdAt DEFAULT SYSUTCDATETIME()
);
INSERT INTO sny.messageStatus (code, name, description, isFinal, needsReview, sortOrder) VALUES
    ('RECEIVED', N'Received', N'Stored, waiting for the processing job', 0, 0, 1),
    ('MATCHED', N'Matched', N'Settled a transaction', 1, 0, 2),
    ('IGNORED', N'Ignored', N'An ignored notice', 1, 0, 3),
    ('UNMATCHED', N'Unmatched', N'Parsed as a payment, but no transaction fits', 0, 1, 4),
    ('UNPARSED', N'Unparsed', N'No template understood it', 0, 1, 5),
    ('REJECTED', N'Rejected', N'The sender is not in the phone''s listen list', 1, 0, 6),
    ('DISMISSED', N'Dismissed', N'An operator closed it with a note', 1, 0, 7);
