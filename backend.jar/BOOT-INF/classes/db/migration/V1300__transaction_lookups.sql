-- V1300: the one lookup of the transaction tables that V1200 did not create: the status
-- of one step of one attempt of a job. transactionType, transactionStatus, stepOutcome, screenVerdict and
-- callbackStatus were created by V1200. Mirrored by the Java enum StepStatus (EnumSeedTest).

CREATE TABLE sny.stepStatus (
    code         VARCHAR(32)   NOT NULL CONSTRAINT PK_stepStatus PRIMARY KEY,
    name         NVARCHAR(100) NOT NULL,
    description  NVARCHAR(500) NULL,
    sortOrder    INT           NOT NULL CONSTRAINT DF_stepStatus_sortOrder DEFAULT 0,
    isActive     BIT           NOT NULL CONSTRAINT DF_stepStatus_isActive DEFAULT 1,
    createdAt    DATETIME2(3)  NOT NULL CONSTRAINT DF_stepStatus_createdAt DEFAULT SYSUTCDATETIME()
);
INSERT INTO sny.stepStatus (code, name, description, sortOrder) VALUES
    ('PENDING', N'Pending', N'Handed to the phone with the job; no result yet', 1),
    ('DONE', N'Done', N'The phone reported it and the job went on (or ended well)', 2),
    ('FAILED', N'Failed', N'The phone reported it and the job stopped there', 3),
    ('SKIPPED', N'Skipped', N'Never run: the attempt ended before it', 4);
