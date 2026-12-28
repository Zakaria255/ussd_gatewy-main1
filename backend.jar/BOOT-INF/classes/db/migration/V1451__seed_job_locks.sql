-- V1451: the job lock row of the message job : only one instance processes messages at a time.
INSERT INTO sny.jobLock (jobName) VALUES
    ('MessageProcessingJob');
