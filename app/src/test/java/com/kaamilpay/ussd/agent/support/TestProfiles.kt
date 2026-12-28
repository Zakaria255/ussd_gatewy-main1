package com.kaamilpay.ussd.agent.support

import com.kaamilpay.ussd.agent.api.DeviceProfile
import com.kaamilpay.ussd.agent.api.DeviceSettings
import com.kaamilpay.ussd.agent.api.PayinListener
import com.kaamilpay.ussd.agent.api.UssdCapability

/** Device profiles for tests: a phone with USSD and SMS, and the variants without one of them. */
object TestProfiles {

    val settings = DeviceSettings(
        heartbeatSeconds = 30,
        claimPollSeconds = 5,
        ussdStepTimeoutSeconds = 20,
        smsBatchSize = 10,
        ussdSendLabels = listOf("send", "ok"),
        ussdCancelLabels = listOf("cancel"),
    )

    val ussd = UssdCapability(
        providerCode = "EVC_PLUS",
        phoneNumber = "252615000001",
        canExecutePayout = true,
        canExecuteNameCheck = true,
        isPinSet = true,
    )

    val listener = PayinListener(
        providerCode = "EVC_PLUS",
        senderIds = listOf("192", "EVCPlus"),
        walletPhoneNumber = "252615000001",
    )

    fun full(profileVersion: Long = 4, smsBatchSize: Int = 10) = DeviceProfile(
        deviceCode = "EVC-01",
        name = "EVC cashier 1",
        clientCode = "KAAMILPAY",
        ussd = ussd,
        payinListeners = listOf(listener),
        settings = settings.copy(smsBatchSize = smsBatchSize),
        profileVersion = profileVersion,
    )

    fun smsOnly() = full().copy(ussd = null)

    fun ussdOnly() = full().copy(payinListeners = emptyList())
}
