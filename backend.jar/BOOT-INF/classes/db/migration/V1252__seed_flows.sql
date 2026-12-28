-- V1252: the USSD flows of the seeded providers. READ_RESULT reads the final screen;
-- READ_AND_CANCEL reads the confirmation and does not accept it; an INPUT_PIN step types {PIN}.
-- expectedScreenText is the prompt of the screen the step must lead to (the EVC_* prompt templates of V1253), NULL
-- where the screen is not known yet; every value is listed in the README ("To confirm on a real phone").
-- SeedFlowTest runs every flow below through FlowValidator, the rules of the API.

-- EVC Plus pay-out: 9 steps, completed by the provider's confirmation SMS. The commit step is
-- step 8, the "1" that accepts "Ma hubtaa inaad $X u wareejisid …?".
INSERT INTO sny.ussdFlow (providerId, flowTypeCode, code, name, requiresSmsConfirmation, isDefault, isActive,
                          createdBy, updatedBy)
SELECT id, 'PAYOUT', 'EVC_SEND_MONEY', N'EVC Plus send money', 1, 1, 1, N'job:V1252', N'job:V1252'
FROM sny.provider WHERE code = 'EVC_PLUS';

INSERT INTO sny.ussdFlowStep (ussdFlowId, stepNumber, stepTypeCode, inputTemplate, expectedScreenText, isCommitStep)
SELECT f.id, s.stepNumber, s.stepTypeCode, s.inputTemplate, s.expectedScreenText, s.isCommitStep
FROM sny.ussdFlow f
JOIN sny.provider p ON p.id = f.providerId
CROSS JOIN (VALUES
    (1, 'DIAL', N'*712#', N'Geli PIN', 0),
    (2, 'INPUT_PIN', N'{PIN}', N'Uwareeji', 0),
    (3, 'INPUT', N'2', N'Mobile', 0),
    (4, 'INPUT', N'{PHONE_NUMBER}', N'xisaabtada', 0),
    (5, 'INPUT', N'1', N'lacagta', 0),
    (6, 'INPUT', N'{AMOUNT}', N'AdminPIN', 0),
    (7, 'INPUT_PIN', N'{PIN}', N'hubtaa', 0),
    (8, 'INPUT', N'1', NULL, 1),
    (9, 'READ_RESULT', NULL, NULL, 0)
) AS s (stepNumber, stepTypeCode, inputTemplate, expectedScreenText, isCommitStep)
WHERE p.code = 'EVC_PLUS' AND f.code = 'EVC_SEND_MONEY';

-- EVC Plus name check: 8 steps, ends with READ_AND_CANCEL before the final "1". A name check has no amount: step 6
-- types the fixed amount 1 ("Ma hubtaa inaad $1.00 u wareejisid …"); the dialog is cancelled, so nothing is sent.
INSERT INTO sny.ussdFlow (providerId, flowTypeCode, code, name, requiresSmsConfirmation, isDefault, isActive,
                          createdBy, updatedBy)
SELECT id, 'NAME_CHECK', 'EVC_NAME_CHECK', N'EVC Plus name check', 0, 1, 1, N'job:V1252', N'job:V1252'
FROM sny.provider WHERE code = 'EVC_PLUS';

INSERT INTO sny.ussdFlowStep (ussdFlowId, stepNumber, stepTypeCode, inputTemplate, expectedScreenText, isCommitStep)
SELECT f.id, s.stepNumber, s.stepTypeCode, s.inputTemplate, s.expectedScreenText, s.isCommitStep
FROM sny.ussdFlow f
JOIN sny.provider p ON p.id = f.providerId
CROSS JOIN (VALUES
    (1, 'DIAL', N'*712#', N'Geli PIN', 0),
    (2, 'INPUT_PIN', N'{PIN}', N'Uwareeji', 0),
    (3, 'INPUT', N'2', N'Mobile', 0),
    (4, 'INPUT', N'{PHONE_NUMBER}', N'xisaabtada', 0),
    (5, 'INPUT', N'1', N'lacagta', 0),
    (6, 'INPUT', N'1', N'AdminPIN', 0),
    (7, 'INPUT_PIN', N'{PIN}', N'hubtaa', 0),
    (8, 'READ_AND_CANCEL', NULL, NULL, 0)
) AS s (stepNumber, stepTypeCode, inputTemplate, expectedScreenText, isCommitStep)
WHERE p.code = 'EVC_PLUS' AND f.code = 'EVC_NAME_CHECK';

-- Sahal name check: 2 steps (DIAL *883*{PHONE_NUMBER}*1#, READ_AND_CANCEL). The first screen is not known yet, so it
-- has no expected text.
INSERT INTO sny.ussdFlow (providerId, flowTypeCode, code, name, requiresSmsConfirmation, isDefault, isActive,
                          createdBy, updatedBy)
SELECT id, 'NAME_CHECK', 'SAHAL_NAME_CHECK', N'Sahal name check', 0, 1, 1, N'job:V1252', N'job:V1252'
FROM sny.provider WHERE code = 'SAHAL';

INSERT INTO sny.ussdFlowStep (ussdFlowId, stepNumber, stepTypeCode, inputTemplate, expectedScreenText, isCommitStep)
SELECT f.id, s.stepNumber, s.stepTypeCode, s.inputTemplate, s.expectedScreenText, s.isCommitStep
FROM sny.ussdFlow f
JOIN sny.provider p ON p.id = f.providerId
CROSS JOIN (VALUES
    (1, 'DIAL', N'*883*{PHONE_NUMBER}*1#', NULL, 0),
    (2, 'READ_AND_CANCEL', NULL, NULL, 0)
) AS s (stepNumber, stepTypeCode, inputTemplate, expectedScreenText, isCommitStep)
WHERE p.code = 'SAHAL' AND f.code = 'SAHAL_NAME_CHECK';

-- Sahal pay-out: follows the Sahal name check: the same dial with the amount instead of 1, then the PIN its
-- confirmation screen asks for (SAHAL_USSD_NAME_FOUND matches 'Fadlan Geli PIN-kaaga'), which is the commit step. It is seeded SWITCHED OFF (isActive = 0): Sahal pay-outs answer
-- KPU-4304 until an operator confirms the menu on a real SIM and switches the flow on (README).
INSERT INTO sny.ussdFlow (providerId, flowTypeCode, code, name, requiresSmsConfirmation, isDefault, isActive,
                          createdBy, updatedBy)
SELECT id, 'PAYOUT', 'SAHAL_SEND_MONEY', N'Sahal send money (to confirm)', 1, 1, 0, N'job:V1252', N'job:V1252'
FROM sny.provider WHERE code = 'SAHAL';

INSERT INTO sny.ussdFlowStep (ussdFlowId, stepNumber, stepTypeCode, inputTemplate, expectedScreenText, isCommitStep)
SELECT f.id, s.stepNumber, s.stepTypeCode, s.inputTemplate, s.expectedScreenText, s.isCommitStep
FROM sny.ussdFlow f
JOIN sny.provider p ON p.id = f.providerId
CROSS JOIN (VALUES
    (1, 'DIAL', N'*883*{PHONE_NUMBER}*{AMOUNT}#', N'PIN-kaaga', 0),
    (2, 'INPUT_PIN', N'{PIN}', NULL, 1),
    (3, 'READ_RESULT', NULL, NULL, 0)
) AS s (stepNumber, stepTypeCode, inputTemplate, expectedScreenText, isCommitStep)
WHERE p.code = 'SAHAL' AND f.code = 'SAHAL_SEND_MONEY';
