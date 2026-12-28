-- V2350: the session revoke reason of U-AUTH.08. When a portal user changes
-- the password, every other session of that user ends with this reason. Java enum SessionRevokeReason mirrors it.

INSERT INTO sny.sessionRevokeReason (code, name, sortOrder) VALUES
    ('PASSWORD_CHANGED', N'The user changed the password', 9);
