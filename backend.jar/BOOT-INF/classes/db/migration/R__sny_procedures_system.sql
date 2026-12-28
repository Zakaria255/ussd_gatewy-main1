-- ============================================================================================================
-- R: gateway procedures of module "system": cache versions
-- and job locks. Called by repo/system/*Repo. Copies of the admin procedures of the same names.
-- Every procedure ends with @O_STATUS_CODE / @O_STATUS_MESSAGE ('200' ok, '400' caller mistake, '404' not found,
-- '409' conflict); every output has a NULL default so ops can EXEC a procedure from sqlcmd without declaring outputs.
-- Write procedures declare text inputs one longer than their column, so an over-long value fails in the
-- INSERT / UPDATE (error 2628) instead of being cut off silently at the parameter.
-- ============================================================================================================

-- Every cache group with its current version (polled by CacheVersionJob).
CREATE OR ALTER PROCEDURE sny.GET_CACHE_VERSIONS
    @O_STATUS_CODE     NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE  NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        SELECT cacheName, versionNumber, changedAt, changedBy, reason
        FROM sny.cacheVersion
        ORDER BY cacheName;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- Adds 1 to one cache group, or to every group for 'ALL'; every gateway instance then reloads it. Unknown → '404'.
CREATE OR ALTER PROCEDURE sny.BUMP_CACHE_VERSION
    @P_CACHE_NAME      VARCHAR(49),
    @P_CHANGED_BY      NVARCHAR(129),
    @P_REASON          NVARCHAR(501),
    @O_ROWS            INT           = NULL OUTPUT,
    @O_STATUS_CODE     NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE  NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        UPDATE sny.cacheVersion
        SET versionNumber = versionNumber + 1,
            changedAt = SYSUTCDATETIME(),
            changedBy = @P_CHANGED_BY,
            reason = @P_REASON
        WHERE @P_CACHE_NAME = 'ALL' OR cacheName = CAST(@P_CACHE_NAME AS VARCHAR(48));
        SET @O_ROWS = @@ROWCOUNT;

        IF @O_ROWS = 0
        BEGIN
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Cache group ', @P_CACHE_NAME, ' does not exist');
            RETURN;
        END;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- Takes a job lock when it is free or expired, in one UPDATE. @O_ACQUIRED = 1 when this caller holds it.
CREATE OR ALTER PROCEDURE sny.START_JOB
    @P_JOB_NAME        VARCHAR(65),
    @P_NOW             DATETIME2(3),
    @P_LOCK_UNTIL      DATETIME2(3),
    @P_LOCKED_BY       NVARCHAR(129),
    @O_ACQUIRED        BIT           = NULL OUTPUT,
    @O_STATUS_CODE     NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE  NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        SET @O_ACQUIRED = 0;
        IF NOT EXISTS (SELECT 1 FROM sny.jobLock WHERE jobName = CAST(@P_JOB_NAME AS VARCHAR(64)))
        BEGIN
            SET @O_STATUS_CODE = '404';
            SET @O_STATUS_MESSAGE = CONCAT('Job ', @P_JOB_NAME, ' has no sny.jobLock row');
            RETURN;
        END;

        UPDATE sny.jobLock
        SET lockedUntil = @P_LOCK_UNTIL,
            lockedBy = @P_LOCKED_BY,
            updatedAt = SYSUTCDATETIME()
        WHERE jobName = CAST(@P_JOB_NAME AS VARCHAR(64))
          AND lockedUntil < @P_NOW;

        IF @@ROWCOUNT = 1
            SET @O_ACQUIRED = 1;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- Releases the lock (only the holder's row) and records the run.
CREATE OR ALTER PROCEDURE sny.END_JOB
    @P_JOB_NAME        VARCHAR(65),
    @P_LOCKED_BY       NVARCHAR(129),
    @P_RESULT          NVARCHAR(501),
    @O_STATUS_CODE     NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE  NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        UPDATE sny.jobLock
        SET lockedUntil = '2000-01-01',
            lastRunAt = SYSUTCDATETIME(),
            lastResult = @P_RESULT,
            updatedAt = SYSUTCDATETIME()
        WHERE jobName = CAST(@P_JOB_NAME AS VARCHAR(64))
          AND lockedBy = @P_LOCKED_BY;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- U-ADM.27: every active row of the lookups the portal shows, in one result set
-- (lookupName, then sortOrder). messageChannelCode, isFinal and needsReview are set only where the lookup has them.
CREATE OR ALTER PROCEDURE sny.GET_LOOKUPS
    @O_STATUS_CODE     NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE  NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        SELECT lookupName, code, name, description, sortOrder, messageChannelCode, isFinal, needsReview
        FROM (
            SELECT 'userType' AS lookupName, code, name, description, sortOrder,
                   CAST(NULL AS VARCHAR(32)) AS messageChannelCode, CAST(NULL AS BIT) AS isFinal,
                   CAST(NULL AS BIT) AS needsReview
            FROM sny.userType WHERE isActive = 1
            UNION ALL
            SELECT 'flowType', code, name, description, sortOrder, NULL, NULL, NULL
            FROM sny.flowType WHERE isActive = 1
            UNION ALL
            SELECT 'stepType', code, name, description, sortOrder, NULL, NULL, NULL
            FROM sny.stepType WHERE isActive = 1
            UNION ALL
            SELECT 'messageChannel', code, name, description, sortOrder, NULL, NULL, NULL
            FROM sny.messageChannel WHERE isActive = 1
            UNION ALL
            SELECT 'messageType', code, name, description, sortOrder, messageChannelCode, NULL, NULL
            FROM sny.messageType WHERE isActive = 1
            UNION ALL
            SELECT 'failureReason', code, name, description, sortOrder, NULL, NULL, NULL
            FROM sny.failureReason WHERE isActive = 1
            UNION ALL
            SELECT 'transactionType', code, name, description, sortOrder, NULL, NULL, NULL
            FROM sny.transactionType WHERE isActive = 1
            UNION ALL
            SELECT 'transactionStatus', code, name, description, sortOrder, NULL, isFinal, NULL
            FROM sny.transactionStatus WHERE isActive = 1
            UNION ALL
            SELECT 'stepOutcome', code, name, description, sortOrder, NULL, NULL, NULL
            FROM sny.stepOutcome WHERE isActive = 1
            UNION ALL
            SELECT 'screenVerdict', code, name, description, sortOrder, NULL, NULL, NULL
            FROM sny.screenVerdict WHERE isActive = 1
            UNION ALL
            SELECT 'callbackStatus', code, name, description, sortOrder, NULL, NULL, NULL
            FROM sny.callbackStatus WHERE isActive = 1
            UNION ALL
            SELECT 'messageStatus', code, name, description, sortOrder, NULL, isFinal, needsReview
            FROM sny.messageStatus WHERE isActive = 1
        ) AS lookups
        ORDER BY lookupName, sortOrder, code;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO
