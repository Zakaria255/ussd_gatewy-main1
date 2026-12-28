-- V1251: the two seeded providers. Values only; no PIN, secret, client,
-- user or phone is seeded. Every value is editable through U-ADM.23 and the README lists the ones to confirm on a SIM.

-- EVC_PLUS: sender id 192, USSD menu *712#; numbers 252 + 9 local digits; USD.
-- EVC Plus has no pay-in dial string: the customer pays through the *712# menu, so only the instructions are
-- seeded (they follow the pay-out flow's menu: 2 = Uwareeji EVCPlus).
INSERT INTO sny.provider (code, name, currencyCode, smsSenderIds, phoneCountryPrefix, localNumberLength, amountDecimals,
                          payinDialTemplate, payinInstructions, createdBy, updatedBy) VALUES
    ('EVC_PLUS', N'EVC Plus', 'USD', N'192', '252', 9, 2, NULL,
     N'Dial *712#, choose 2 (Uwareeji EVCPlus) and send {AMOUNT} {CURRENCY} to {CASHIER_PHONE}, then confirm with your PIN.',
     N'job:V1251', N'job:V1251');

-- SAHAL: sender id 8989; pay-in dial string '*880*{CASHIER_PHONE}*{AMOUNT}#'; numbers and currency as EVC Plus.
INSERT INTO sny.provider (code, name, currencyCode, smsSenderIds, phoneCountryPrefix, localNumberLength, amountDecimals,
                          payinDialTemplate, payinInstructions, createdBy, updatedBy) VALUES
    ('SAHAL', N'Sahal', 'USD', N'8989', '252', 9, 2, N'*880*{CASHIER_PHONE}*{AMOUNT}#',
     N'Dial *880*{CASHIER_PHONE}*{AMOUNT}# and confirm with your PIN.',
     N'job:V1251', N'job:V1251');
