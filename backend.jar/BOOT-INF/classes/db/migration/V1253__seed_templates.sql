-- V1253: the message templates of the seeded providers: what an SMS or a USSD
-- screen of EVC Plus or Sahal means. Each row carries a sample text; the named groups are the standard
-- names (payerPhone, recipientName, receiverPhone, providerReference, transactionTime, balance, amount). A Java
-- pattern cannot name two groups alike, so where a text holds the number twice (in brackets and after "Tel:") the
-- number in brackets is read. Every pattern is compiled case-insensitive (SafeRegex). SeedTemplateTest runs every row through TemplateValidator and the sample messages.
--
-- Priorities (lower is tried first): a name found 10, a success 20s, a failure 30s, a prompt 50s, the generic
-- "Macmil" failure after the prompts.

-- EVC Plus ---------------------------------------------------------------------------------------------------
INSERT INTO sny.messageTemplate (providerId, messageChannelCode, messageTypeCode, code, name, senderId, flowTypeCode,
                                 matchText, regexPattern, failureReasonCode, isRetryable, priority, createdBy,
                                 updatedBy)
SELECT p.id, t.channel, t.messageType, t.code, t.name, t.senderId, t.flowType, t.matchText, t.regexPattern,
       t.failureReason, t.isRetryable, t.priority, N'job:V1253', N'job:V1253'
FROM sny.provider p
CROSS JOIN (VALUES
    -- EVC_PAYIN_RECEIVED: "[-EVCPlus-] waxaad $220 ka heshay 0615000008, Tar: 10/05/26 02:36:46 haraagagu waa $220.02."
    ('SMS', 'PAYIN_RECEIVED', 'EVC_PAYIN_RECEIVED', N'EVC Plus pay-in received', '192', NULL, N'ka heshay', N'\[\-?EVCPlus\-?\]\s+waxaad\s+\$(?<amount>[0-9]+(?:\.[0-9]+)?)\s+ka heshay\s+(?<payerPhone>[0-9]+),\s*Tar:\s*(?<transactionTime>[^,]+(?:AM|PM|:[0-9]{2})),?\s*haraagagu waa \$(?<balance>[0-9]+(?:\.[0-9]+)?)', NULL, 0, 10),
    -- EVC_PAYIN_RECEIVED_ALT: "[-EVCPlus-] waxaad $220.00 ku heshay 0615000008 Tar: 10/05/26 02:36:46 Haraagaaga $220.02"
    ('SMS', 'PAYIN_RECEIVED', 'EVC_PAYIN_RECEIVED_ALT', N'EVC Plus pay-in received (other wording)', '192', NULL, N'ku heshay', N'\[\-?EVCPlus\-?\]\s+waxaad\s+\$(?<amount>[0-9]+(?:\.[0-9]+)?)\s+ku heshay\s+(?<payerPhone>[0-9]+)\s+Tar:\s*(?<transactionTime>[^H]+)\s*Haraagaaga\s+\$(?<balance>[0-9]+(?:\.[0-9]+)?)', NULL, 0, 11),
    -- EVC_PAYOUT_SENT (Tel: optional): "[-EVCPLUS-] $2 ayaad uwareejisay MAGAC TIJAABO(615000009), Tar: 13/05/26 21:05:25, Haraagaagu waa $9.045."
    ('SMS', 'PAYOUT_SENT', 'EVC_PAYOUT_SENT', N'EVC Plus pay-out sent', '192', NULL, N'uwareejisay', N'\[-?EVCPlus-?\]\s+\$(?<amount>[0-9]+(?:\.[0-9]+)?)\s+Ayaad uwareejisay\s+(?<recipientName>[^(]+)\((?<receiverPhone>[0-9]+)\)(?:,?\s*Tel:\s*\+?[0-9]+)?(?:.*?Tar:\s*(?<transactionTime>[0-9]{1,2}/[0-9]{1,2}/[0-9]{2,4}\s+[0-9]{1,2}:[0-9]{2}:[0-9]{2}))?(?:.*?Haraagaagu waa \$(?<balance>[0-9]+(?:\.[0-9]+)?))?', NULL, 0, 20),
    -- EVC_PLUS_VAL_CONFIRM: "Ma hubtaa inaad $1.00 u wareejisid MAGAC TIJAABO(615000009)? 1.Haa 2.Maya"
    ('USSD', 'NAME_FOUND', 'EVC_USSD_NAME_FOUND', N'EVC Plus name found', NULL, 'NAME_CHECK', N'wareejisid', N'u\s+wareejisid\s+(?<recipientName>[^\(]+?)\s*\((?<receiverPhone>\d{4,15})\)', NULL, 0, 10),
    -- EVC_USSD_PAYOUT_FORMAT_A: "[-EVCPlus-] $5.25 Ayaad uwareejisay DUKAAN TIJAABO(619866), Tel: +252615000007, Tar: 10/05/26 23:51:25"
    ('USSD', 'SUCCESS', 'EVC_USSD_PAYOUT_FORMAT_A', N'EVC Plus pay-out confirmed (EVCPlus header)', NULL, 'PAYOUT', N'uwareejisay', N'\[-?EVCPlus-?\]\s+\$(?<amount>[\d,]+(?:\.\d+)?)\s+Ayaad\s+Uwareejisay\s+(?<recipientName>[^(]+)\((?<receiverPhone>[^)]+)\)(?:,?\s*Tel:\s*\+?\d+)?(?:.*?Tar:\s*(?<transactionTime>\d{1,2}/\d{1,2}/\d{2,4}\s+\d{1,2}:\d{2}:\d{2}))?', NULL, 0, 20),
    -- EVC_USSD_PAYOUT_SUCCESS: "waxaad $10 u wareejisay 252611234567 ..."
    ('USSD', 'SUCCESS', 'EVC_USSD_PAYOUT_SUCCESS', N'EVC Plus pay-out success', NULL, 'PAYOUT', N'wareejisay', NULL, NULL, 0, 21),
    -- EVC_USSD_PAYOUT_SUCCESS_ALT: "waxaad xawaaladaysay $10 ..."
    ('USSD', 'SUCCESS', 'EVC_USSD_PAYOUT_SUCCESS_ALT', N'EVC Plus pay-out success (other wording)', NULL, 'PAYOUT', N'xawaaladaysay', NULL, NULL, 0, 22),
    -- EVC_USSD_PAYOUT_SUCCESS_EN
    ('USSD', 'SUCCESS', 'EVC_USSD_PAYOUT_SUCCESS_EN', N'EVC Plus pay-out success (English)', NULL, 'PAYOUT', N'successful', NULL, NULL, 0, 23),
    -- EVC_USSD_FAIL_BALANCE: "lacag kuma jirto" (you have no money)
    ('USSD', 'FAILURE', 'EVC_USSD_FAIL_BALANCE', N'EVC Plus insufficient balance', NULL, NULL, N'lacag kuma jirto', NULL, 'INSUFFICIENT_BALANCE', 0, 30),
    -- EVC_USSD_FAIL_PIN: "PIN-ka"; every screen is
    -- classified, so the pattern leaves out the PIN prompt itself ("Fadlan Geli PIN-kaaga", "AdminPIN-kaaga")
    ('USSD', 'FAILURE', 'EVC_USSD_FAIL_PIN', N'EVC Plus wrong PIN', NULL, NULL, N'PIN-ka', N'PIN-ka(?!aga)', 'WRONG_PIN', 0, 31),
    -- EVC_USSD_FAIL_KHALAD: "khalad" (error / wrong)
    ('USSD', 'FAILURE', 'EVC_USSD_FAIL_KHALAD', N'EVC Plus error (khalad)', NULL, NULL, N'khalad', NULL, 'PROVIDER_ERROR', 0, 32),
    -- EVC_DIAL_PIN_PROMPT: "Fadlan Geli PIN-kaaga" after *712#
    ('USSD', 'PROMPT', 'EVC_DIAL_PIN_PROMPT', N'EVC Plus first PIN prompt', NULL, NULL, N'Geli PIN', NULL, NULL, 0, 50),
    -- EVC_DIAL_MENU: the main menu ("2. Uwareeji EVCPlus")
    ('USSD', 'PROMPT', 'EVC_DIAL_MENU', N'EVC Plus main menu', NULL, NULL, N'Uwareeji', NULL, NULL, 0, 51),
    -- EVC_INPUT_MOBILE: "Fadlan Geli Mobile-ka"
    ('USSD', 'PROMPT', 'EVC_INPUT_MOBILE', N'EVC Plus enter the mobile number', NULL, NULL, N'Mobile', NULL, NULL, 0, 52),
    -- EVC_INPUT_KHIDMADA: "Khidmada ma xisaabtada ayaa laga jarayaa? 1.Haa 2.Maya"
    ('USSD', 'PROMPT', 'EVC_INPUT_KHIDMADA', N'EVC Plus service charge question', NULL, NULL, N'xisaabtada', NULL, NULL, 0, 53),
    -- EVC_INPUT_LACAGTA: "Fadlan Geli lacagta"
    ('USSD', 'PROMPT', 'EVC_INPUT_LACAGTA', N'EVC Plus enter the amount', NULL, NULL, N'lacagta', NULL, NULL, 0, 54),
    -- EVC_INPUT_ADMINPIN: "Fadlan Geli AdminPIN-kaaga"
    ('USSD', 'PROMPT', 'EVC_INPUT_ADMINPIN', N'EVC Plus AdminPIN prompt', NULL, NULL, N'AdminPIN', NULL, NULL, 0, 55),
    -- EVC_INPUT_HUBTAA: "Ma hubtaa inaad $X u wareejisid ...? 1.Haa 2.Maya"
    ('USSD', 'PROMPT', 'EVC_INPUT_HUBTAA', N'EVC Plus confirm the transfer', NULL, NULL, N'hubtaa', NULL, NULL, 0, 56),
    -- EVC_DIAL_ERROR_MACMIL / EVC_INPUT_ERROR: "Macmil, ..." (dear customer: an error)
    ('USSD', 'FAILURE', 'EVC_USSD_FAIL_MACMIL', N'EVC Plus error (Macmil)', NULL, NULL, N'Macmil', NULL, 'PROVIDER_ERROR', 0, 60)
) AS t (channel, messageType, code, name, senderId, flowType, matchText, regexPattern, failureReason, isRetryable, priority)
WHERE p.code = 'EVC_PLUS';

-- Sahal ------------------------------------------------------------------------------------------------------
INSERT INTO sny.messageTemplate (providerId, messageChannelCode, messageTypeCode, code, name, senderId, flowTypeCode,
                                 matchText, regexPattern, failureReasonCode, isRetryable, priority, createdBy,
                                 updatedBy)
SELECT p.id, t.channel, t.messageType, t.code, t.name, t.senderId, t.flowType, t.matchText, t.regexPattern,
       t.failureReason, t.isRetryable, t.priority, N'job:V1253', N'job:V1253'
FROM sny.provider p
CROSS JOIN (VALUES
    -- SAHAL_PAYIN_RECEIVED: "[SAHAL] Tix: 123456, Waxaad $5.00 ka heshay MAGAC (907000111) Tar 20/11/26 09:41:15"
    ('SMS', 'PAYIN_RECEIVED', 'SAHAL_PAYIN_RECEIVED', N'Sahal pay-in received', '8989', NULL, N'ka heshay', N'Tix:\s*(?<providerReference>[0-9]+),\s*Waxaad\s+\$\s*(?<amount>[0-9][0-9.,]*)\s+ka heshay\s+[^(]*\((?<payerPhone>[0-9]+)\)(?:\s*Tar:?\s*(?<transactionTime>[0-9/]+\s+[0-9:]+))?', NULL, 0, 10),
    -- SAHAL_PAYOUT_CONFIRM: "Tix: 654321, $ 3.50 ayaad u dirtay MAGAC KALE(907000222) Tar 20/11/26 10:00:00"
    ('SMS', 'PAYOUT_SENT', 'SAHAL_PAYOUT_SENT', N'Sahal pay-out sent', '8989', NULL, N'ayaad u dirtay', N'Tix:\s*(?<providerReference>\d+),\s*\$\s*(?<amount>[\d.]+)\s*ayaad u dirtay\s+(?<recipientName>[A-Z\s]+)\((?<receiverPhone>\d+)\)\s*Tar\s*(?<transactionTime>[\d/]+\s+[\d:]+)', NULL, 0, 20),
    -- SAHAL_VAL_CONFIRM: the confirmation screen of *883*{PHONE_NUMBER}*1# ("... u dirtid: NAME (phone) ... Fadlan Geli PIN-kaaga")
    ('USSD', 'NAME_FOUND', 'SAHAL_USSD_NAME_FOUND', N'Sahal name found', NULL, 'NAME_CHECK', N'Fadlan Geli PIN-kaaga', N'u\s+dirtid\s*:\s*(?<recipientName>[^\(]+?)\s*\((?<receiverPhone>\d{4,15})\)', NULL, 0, 10)
) AS t (channel, messageType, code, name, senderId, flowType, matchText, regexPattern, failureReason, isRetryable, priority)
WHERE p.code = 'SAHAL';
