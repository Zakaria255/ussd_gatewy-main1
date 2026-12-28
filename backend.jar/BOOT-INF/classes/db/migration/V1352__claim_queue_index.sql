-- V1352: the index of the claim. Numbered after the transaction seeds
-- because V1351 was applied before this change and Flyway runs no migration out of order. IX_gatewayTransaction_claim of V1301
-- starts with the transaction type, so a phone that may run both types needed a sort of every queued row of its
-- provider before TOP (1): the claim read, and with UPDLOCK held, every queued row, and the other phones claiming at
-- the same moment skipped them all (READPAST) and found no job (JobConcurrencyIT). This index is in claim order
-- (provider, QUEUED, oldest first), so the claim reads one free row and stops; CLAIM_NEXT_JOB names it.
CREATE INDEX IX_gatewayTransaction_queue
    ON sny.gatewayTransaction (providerId, transactionStatusCode, id) INCLUDE (transactionTypeCode, clientId, expiresAt);
DROP INDEX IX_gatewayTransaction_claim ON sny.gatewayTransaction;
