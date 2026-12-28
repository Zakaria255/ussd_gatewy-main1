-- V1151: the gateway cache groups: provider data (providers, flows, steps, client links),
-- message templates and the access data the filter caches (users, devices, clients).
INSERT INTO sny.cacheVersion (cacheName, changedBy, reason) VALUES
    ('provider', N'job:V1151', N'Initial version'),
    ('template', N'job:V1151', N'Initial version'),
    ('access', N'job:V1151', N'Initial version');
