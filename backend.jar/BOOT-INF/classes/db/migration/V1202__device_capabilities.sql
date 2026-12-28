-- V1202: what a cashier phone may do and the table types of the admin
-- writes that replace a list in one call. sny.device was created in V1104 with its identity and binding columns
--; its USSD columns arrive here with sny.provider, which they reference:
-- * ussdProviderId: the ONE provider this phone dials USSD for (NULL = it only listens for SMS); the capability flags
--   and the PIN need it (CK_device_ussd), so "one provider per phone for USSD" cannot be broken by data;
-- * pinEncrypted: the wallet PIN of that SIM, AES-256-GCM with SNY_PIN_KEY, write-only in the API;
-- * pendingSmsCount: the heartbeat's count of messages still in the phone's outbox.
-- sny.devicePayinProvider is the list of providers a phone listens for, each on its own wallet number; one number of
-- one provider belongs to one phone (UQ_devicePayinProvider_provider_wallet).

ALTER TABLE sny.device ADD
    ussdProviderId       BIGINT        NULL CONSTRAINT FK_device_ussdProviderId REFERENCES sny.provider (id),
    ussdPhoneNumber      VARCHAR(20)   NULL,
    canExecutePayout     BIT           NOT NULL CONSTRAINT DF_device_canExecutePayout DEFAULT 0,
    canExecuteNameCheck  BIT           NOT NULL CONSTRAINT DF_device_canExecuteNameCheck DEFAULT 0,
    pinEncrypted         VARCHAR(400)  NULL,
    pinKeyVersion        INT           NULL,
    pendingSmsCount      INT           NULL;
GO

ALTER TABLE sny.device ADD CONSTRAINT CK_device_ussd CHECK (ussdProviderId IS NOT NULL
    OR (canExecutePayout = 0 AND canExecuteNameCheck = 0 AND pinEncrypted IS NULL AND ussdPhoneNumber IS NULL));
ALTER TABLE sny.device ADD CONSTRAINT CK_device_pendingSmsCount CHECK (pendingSmsCount IS NULL OR pendingSmsCount >= 0);
ALTER TABLE sny.device ADD CONSTRAINT CK_device_batteryPercent CHECK (batteryPercent IS NULL OR batteryPercent <= 100);
CREATE INDEX IX_device_ussdProviderId_isActive ON sny.device (ussdProviderId, isActive);
GO

CREATE TABLE sny.devicePayinProvider (
    deviceId           BIGINT         NOT NULL CONSTRAINT FK_devicePayinProvider_deviceId REFERENCES sny.device (id),
    providerId         BIGINT         NOT NULL CONSTRAINT FK_devicePayinProvider_providerId REFERENCES sny.provider (id),
    walletPhoneNumber  VARCHAR(20)    NOT NULL,
    isActive           BIT            NOT NULL CONSTRAINT DF_devicePayinProvider_isActive DEFAULT 1,
    createdAt          DATETIME2(3)   NOT NULL CONSTRAINT DF_devicePayinProvider_createdAt DEFAULT SYSUTCDATETIME(),
    updatedAt          DATETIME2(3)   NOT NULL CONSTRAINT DF_devicePayinProvider_updatedAt DEFAULT SYSUTCDATETIME(),
    updatedBy          NVARCHAR(128)  NULL,
    CONSTRAINT PK_devicePayinProvider PRIMARY KEY (deviceId, providerId),
    CONSTRAINT UQ_devicePayinProvider_provider_wallet UNIQUE (providerId, walletPhoneNumber)
);
GO

-- The steps of a USSD flow, saved as a whole (U-ADM.25–26). Text columns one longer than their table columns, so an
-- over-long value fails in the INSERT instead of being cut off.
CREATE TYPE sny.FLOW_STEP_TVP AS TABLE (
    stepNumber          INT            NOT NULL,
    stepTypeCode        VARCHAR(33)    NOT NULL,
    inputTemplate       NVARCHAR(201)  NULL,
    expectedScreenText  NVARCHAR(201)  NULL,
    isCommitStep        BIT            NOT NULL
);
GO

-- The pay-in listen list of a phone, replaced as a whole (U-ADM.20).
CREATE TYPE sny.PAYIN_PROVIDER_TVP AS TABLE (
    providerId         BIGINT        NOT NULL,
    walletPhoneNumber  VARCHAR(21)   NOT NULL,
    isActive           BIT           NOT NULL
);
GO
