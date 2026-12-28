-- ============================================================================================================
-- R: gateway procedures of module "flow" (U-ADM.24–26): USSD flows
-- and their steps. Called by repo/flow/FlowRepo. Conventions as R__sny_procedures_client.sql.
-- FlowValidator checks every flow rule in Java first, with a field error per step; these procedures check
-- again what the database must never hold (the database is the last line): the commit-step rule (one commit step in a
-- PAYOUT flow, none in a NAME_CHECK flow; 'INVALID_STEPS') and one default active flow per provider and type (saving a
-- default flow clears the flag of the other one in the same transaction). Saving a flow replaces its steps.
-- sny.ussdFlow has a filtered unique index: created by Flyway with QUOTED_IDENTIFIER ON; by hand use sqlcmd -I.
-- ============================================================================================================

-- U-ADM.24 (one provider), one flow (@P_FLOW_ID), or every flow (both NULL). RS1 the flows by provider, type and code;
-- RS2 their steps in order.
CREATE OR ALTER PROCEDURE sny.GET_FLOWS
    @P_PROVIDER_ID     BIGINT,
    @P_FLOW_ID         BIGINT,
    @O_STATUS_CODE     NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE  NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        SELECT f.id, f.providerId, f.flowTypeCode, f.code, f.name, f.requiresSmsConfirmation, f.isDefault, f.isActive,
               f.updatedAt, f.updatedBy, f.rowVersion
        FROM sny.ussdFlow f
        WHERE (@P_PROVIDER_ID IS NULL OR f.providerId = @P_PROVIDER_ID)
          AND (@P_FLOW_ID IS NULL OR f.id = @P_FLOW_ID)
        ORDER BY f.providerId, f.flowTypeCode, f.code
        OPTION (RECOMPILE);

        SELECT s.ussdFlowId, s.stepNumber, s.stepTypeCode, s.inputTemplate, s.expectedScreenText, s.isCommitStep
        FROM sny.ussdFlowStep s
        JOIN sny.ussdFlow f ON f.id = s.ussdFlowId
        WHERE (@P_PROVIDER_ID IS NULL OR f.providerId = @P_PROVIDER_ID)
          AND (@P_FLOW_ID IS NULL OR f.id = @P_FLOW_ID)
        ORDER BY s.ussdFlowId, s.stepNumber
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

-- U-ADM.25: a new flow with its steps. 'PROVIDER_NOT_FOUND', 'DUPLICATE_CODE', 'INVALID_STEPS'.
CREATE OR ALTER PROCEDURE sny.INSERT_FLOW
    @P_PROVIDER_ID                BIGINT,
    @P_FLOW_TYPE_CODE             VARCHAR(33),
    @P_CODE                       VARCHAR(49),
    @P_NAME                       NVARCHAR(101),
    @P_REQUIRES_SMS_CONFIRMATION  BIT,
    @P_IS_DEFAULT                 BIT,
    @P_IS_ACTIVE                  BIT,
    @P_STEPS                      sny.FLOW_STEP_TVP READONLY,
    @P_CREATED_BY                 NVARCHAR(129),
    @O_FLOW_ID                    BIGINT        = NULL OUTPUT,
    @O_REASON                     VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE                NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE             NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    DECLARE @ownTransaction BIT = 0;
    BEGIN TRY
        IF NOT EXISTS (SELECT 1 FROM sny.provider WHERE id = @P_PROVIDER_ID)
        BEGIN
            SET @O_REASON = 'PROVIDER_NOT_FOUND';
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Provider ', @P_PROVIDER_ID, ' does not exist');
            RETURN;
        END;
        IF EXISTS (SELECT 1 FROM sny.ussdFlow WHERE providerId = @P_PROVIDER_ID AND code = @P_CODE)
        BEGIN
            SET @O_REASON = 'DUPLICATE_CODE';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'A flow with this code already exists for the provider';
            RETURN;
        END;
        DECLARE @commitSteps INT = (SELECT COUNT(*) FROM @P_STEPS WHERE isCommitStep = 1);
        IF (@P_FLOW_TYPE_CODE = 'PAYOUT' AND @commitSteps <> 1) OR (@P_FLOW_TYPE_CODE <> 'PAYOUT' AND @commitSteps <> 0)
        BEGIN
            SET @O_REASON = 'INVALID_STEPS';
            SET @O_STATUS_CODE = '400';
            SET @O_STATUS_MESSAGE = 'A PAYOUT flow has exactly one commit step and a NAME_CHECK flow none';
            RETURN;
        END;

        IF @@TRANCOUNT = 0
        BEGIN
            BEGIN TRANSACTION;
            SET @ownTransaction = 1;
        END;

        IF @P_IS_DEFAULT = 1 AND @P_IS_ACTIVE = 1
            UPDATE sny.ussdFlow
            SET isDefault = 0,
                updatedAt = SYSUTCDATETIME(),
                updatedBy = @P_CREATED_BY,
                rowVersion = rowVersion + 1
            WHERE providerId = @P_PROVIDER_ID
              AND flowTypeCode = @P_FLOW_TYPE_CODE
              AND isDefault = 1;

        INSERT INTO sny.ussdFlow (providerId, flowTypeCode, code, name, requiresSmsConfirmation, isDefault, isActive,
                                  createdBy, updatedBy)
        VALUES (@P_PROVIDER_ID, @P_FLOW_TYPE_CODE, @P_CODE, @P_NAME, @P_REQUIRES_SMS_CONFIRMATION, @P_IS_DEFAULT,
                @P_IS_ACTIVE, @P_CREATED_BY, @P_CREATED_BY);
        SET @O_FLOW_ID = SCOPE_IDENTITY();

        INSERT INTO sny.ussdFlowStep (ussdFlowId, stepNumber, stepTypeCode, inputTemplate, expectedScreenText,
                                      isCommitStep)
        SELECT @O_FLOW_ID, stepNumber, stepTypeCode, inputTemplate, expectedScreenText, isCommitStep
        FROM @P_STEPS;

        IF @ownTransaction = 1
            COMMIT TRANSACTION;
        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        IF @callerTransaction = 1
            THROW;
        IF @ownTransaction = 1 AND @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        SET @O_FLOW_ID = NULL;
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-ADM.26: replaces the flow and its steps (type and code stay). Running jobs keep the steps they were given
-- (they are copied at claim time). 'STALE', 'INVALID_STEPS'.
CREATE OR ALTER PROCEDURE sny.UPDATE_FLOW
    @P_FLOW_ID                    BIGINT,
    @P_NAME                       NVARCHAR(101),
    @P_REQUIRES_SMS_CONFIRMATION  BIT,
    @P_IS_DEFAULT                 BIT,
    @P_IS_ACTIVE                  BIT,
    @P_STEPS                      sny.FLOW_STEP_TVP READONLY,
    @P_ROW_VERSION                INT,
    @P_UPDATED_BY                 NVARCHAR(129),
    @O_CURRENT_ROW_VERSION        INT           = NULL OUTPUT,
    @O_REASON                     VARCHAR(32)   = NULL OUTPUT,
    @O_STATUS_CODE                NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE             NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @callerTransaction BIT = CASE WHEN @@TRANCOUNT > 0 OR (@@OPTIONS & 2) = 2 THEN 1 ELSE 0 END;
    DECLARE @ownTransaction BIT = 0;
    BEGIN TRY
        IF @@TRANCOUNT = 0
        BEGIN
            BEGIN TRANSACTION;
            SET @ownTransaction = 1;
        END;

        DECLARE @providerId BIGINT;
        DECLARE @flowTypeCode VARCHAR(32);
        SELECT @O_CURRENT_ROW_VERSION = rowVersion, @providerId = providerId, @flowTypeCode = flowTypeCode
        FROM sny.ussdFlow WITH (UPDLOCK, ROWLOCK)
        WHERE id = @P_FLOW_ID;

        IF @O_CURRENT_ROW_VERSION IS NULL
        BEGIN
            IF @ownTransaction = 1
                COMMIT TRANSACTION;
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('USSD flow ', @P_FLOW_ID, ' does not exist');
            RETURN;
        END;
        IF @O_CURRENT_ROW_VERSION <> @P_ROW_VERSION
        BEGIN
            IF @ownTransaction = 1
                COMMIT TRANSACTION;
            SET @O_REASON = 'STALE';
            SET @O_STATUS_CODE = '409';
            SET @O_STATUS_MESSAGE = 'Changed by someone else';
            RETURN;
        END;
        DECLARE @commitSteps INT = (SELECT COUNT(*) FROM @P_STEPS WHERE isCommitStep = 1);
        IF (@flowTypeCode = 'PAYOUT' AND @commitSteps <> 1) OR (@flowTypeCode <> 'PAYOUT' AND @commitSteps <> 0)
        BEGIN
            IF @ownTransaction = 1
                COMMIT TRANSACTION;
            SET @O_REASON = 'INVALID_STEPS';
            SET @O_STATUS_CODE = '400';
            SET @O_STATUS_MESSAGE = 'A PAYOUT flow has exactly one commit step and a NAME_CHECK flow none';
            RETURN;
        END;

        IF @P_IS_DEFAULT = 1 AND @P_IS_ACTIVE = 1
            UPDATE sny.ussdFlow
            SET isDefault = 0,
                updatedAt = SYSUTCDATETIME(),
                updatedBy = @P_UPDATED_BY,
                rowVersion = rowVersion + 1
            WHERE providerId = @providerId
              AND flowTypeCode = @flowTypeCode
              AND isDefault = 1
              AND id <> @P_FLOW_ID;

        UPDATE sny.ussdFlow
        SET name = @P_NAME,
            requiresSmsConfirmation = @P_REQUIRES_SMS_CONFIRMATION,
            isDefault = @P_IS_DEFAULT,
            isActive = @P_IS_ACTIVE,
            updatedAt = SYSUTCDATETIME(),
            updatedBy = @P_UPDATED_BY,
            rowVersion = rowVersion + 1
        WHERE id = @P_FLOW_ID;
        SET @O_CURRENT_ROW_VERSION = @O_CURRENT_ROW_VERSION + 1;

        DELETE FROM sny.ussdFlowStep WHERE ussdFlowId = @P_FLOW_ID;
        INSERT INTO sny.ussdFlowStep (ussdFlowId, stepNumber, stepTypeCode, inputTemplate, expectedScreenText,
                                      isCommitStep)
        SELECT @P_FLOW_ID, stepNumber, stepTypeCode, inputTemplate, expectedScreenText, isCommitStep
        FROM @P_STEPS;

        IF @ownTransaction = 1
            COMMIT TRANSACTION;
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
