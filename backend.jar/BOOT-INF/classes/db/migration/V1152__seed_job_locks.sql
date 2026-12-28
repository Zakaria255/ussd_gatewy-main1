-- V1152: the job lock rows of the foundation jobs : only one instance runs a job at a time.
INSERT INTO sny.jobLock (jobName) VALUES
    ('CacheVersionJob'),
    ('SessionPurgeJob');
