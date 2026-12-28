-- ============================================================================================================
-- R: gateway procedures of module "log": API and outbound log batches
-- from LogWriter, and the audit row written inside the business transaction. Called by repo/log/LogRepo.
-- Conventions as R__sny_procedures_system.sql.
-- ============================================================================================================

-- One batch of API log rows from LogWriter.
CREATE OR ALTER PROCEDURE sny.INSERT_API_LOGS
    @P_ROWS            sny.API_LOG_TVP READONLY,
    @O_STATUS_CODE     NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE  NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        INSERT INTO sny.apiLog (traceId, clientId, gatewayUserId, userTypeCode, deviceId, endpointId, httpMethod, path,
                                queryString, statusCode, durationMs, clientIp, userAgent, logLevel, requestBody,
                                responseBody, errorCode, errorMessage, stackTrace, createdAt)
        SELECT traceId, clientId, gatewayUserId, userTypeCode, deviceId, endpointId, httpMethod, path,
               queryString, statusCode, durationMs, clientIp, userAgent, logLevel, requestBody,
               responseBody, errorCode, errorMessage, stackTrace, createdAt
        FROM @P_ROWS;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- One batch of outbound call rows from LogWriter.
CREATE OR ALTER PROCEDURE sny.INSERT_OUTBOUND_LOGS
    @P_ROWS            sny.OUTBOUND_LOG_TVP READONLY,
    @O_STATUS_CODE     NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE  NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        INSERT INTO sny.outboundLog (traceId, outboundSystemCode, operation, httpMethod, url, requestHeaders,
                                     statusCode, outcome, durationMs, requestBody, responseBody, errorMessage, createdAt)
        SELECT traceId, outboundSystemCode, operation, httpMethod, url, requestHeaders,
               statusCode, outcome, durationMs, requestBody, responseBody, errorMessage, createdAt
        FROM @P_ROWS;

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO

-- One audit row, called inside the transaction of the change it describes (or, for a failed sign-in, in the
-- transaction of its counter). There is no update or delete procedure for this table: it is append-only.
CREATE OR ALTER PROCEDURE sny.INSERT_AUDIT_LOG
    @P_TRACE_ID         VARCHAR(65),
    @P_ACTOR_TYPE_CODE  VARCHAR(17),
    @P_ACTOR            NVARCHAR(129),
    @P_CLIENT_ID        BIGINT,
    @P_ACTION           VARCHAR(49),
    @P_ENTITY_NAME      VARCHAR(65),
    @P_ENTITY_ID        NVARCHAR(65),
    @P_SUMMARY          NVARCHAR(1001),
    @P_REASON           NVARCHAR(1001),
    @P_BEFORE_JSON      NVARCHAR(MAX),
    @P_AFTER_JSON       NVARCHAR(MAX),
    @P_CLIENT_IP        VARCHAR(65),
    @O_AUDIT_ID         BIGINT        = NULL OUTPUT,
    @O_STATUS_CODE      NVARCHAR(20)  = NULL OUTPUT,
    @O_STATUS_MESSAGE   NVARCHAR(500) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        INSERT INTO sny.auditLog (traceId, actorTypeCode, actor, clientId, action, entityName, entityId, summary,
                                  reason, beforeJson, afterJson, clientIp)
        VALUES (@P_TRACE_ID, @P_ACTOR_TYPE_CODE, @P_ACTOR, @P_CLIENT_ID, @P_ACTION, @P_ENTITY_NAME, @P_ENTITY_ID,
                @P_SUMMARY, @P_REASON, @P_BEFORE_JSON, @P_AFTER_JSON, @P_CLIENT_IP);
        SET @O_AUDIT_ID = SCOPE_IDENTITY();

        SET @O_STATUS_CODE = '200';
        SET @O_STATUS_MESSAGE = 'OK';
    END TRY
    BEGIN CATCH
        SET @O_STATUS_CODE = '500';
        SET @O_STATUS_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ': ', ERROR_MESSAGE());
    END CATCH
END
GO
