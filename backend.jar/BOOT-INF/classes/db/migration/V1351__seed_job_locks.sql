-- V1351: the job lock rows of the transaction jobs : only one instance runs a job at a time.
INSERT INTO sny.jobLock (jobName) VALUES
    ('TransactionExpiryJob'),
    ('CallbackDeliveryJob');
