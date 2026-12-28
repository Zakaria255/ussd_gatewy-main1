package com.kaamilpay.ussd.agent.api

import kotlinx.serialization.Serializable

/** Contract §7.0 `DeviceProfile` (U-DEV.01). Never contains a PIN. */
@Serializable
data class DeviceProfile(
    val deviceCode: String,
    val name: String,
    val clientCode: String,
    val ussd: UssdCapability? = null,
    val payinListeners: List<PayinListener> = emptyList(),
    val settings: DeviceSettings,
    val profileVersion: Long,
) {
    /** The phone may claim jobs: it has a USSD provider and may run at least one job type. */
    val canRunJobs: Boolean
        get() = ussd != null && (ussd.canExecutePayout || ussd.canExecuteNameCheck)

    val forwardsSms: Boolean
        get() = payinListeners.isNotEmpty()
}

/** Contract §7.0 `UssdCapability`. */
@Serializable
data class UssdCapability(
    val providerCode: String,
    val phoneNumber: String,
    val canExecutePayout: Boolean,
    val canExecuteNameCheck: Boolean,
    val isPinSet: Boolean,
)

/** Contract §7.0 `PayinListener`. */
@Serializable
data class PayinListener(
    val providerCode: String,
    val senderIds: List<String>,
    val walletPhoneNumber: String,
)

/** Contract §7.0 `DeviceSettings`: every interval and label the agent uses (S-13.6). */
@Serializable
data class DeviceSettings(
    val heartbeatSeconds: Int,
    val claimPollSeconds: Int,
    val ussdStepTimeoutSeconds: Int,
    val smsBatchSize: Int,
    val ussdSendLabels: List<String>,
    val ussdCancelLabels: List<String>,
)

/** U-DEV.02 request. */
@Serializable
data class HeartbeatRequest(
    val appVersion: String,
    val batteryPercent: Int?,
    val isUssdReady: Boolean,
    val isSmsReady: Boolean,
    val pendingSmsCount: Int,
)

/** U-DEV.02 response `{profileVersion, serverTime}`. */
@Serializable
data class HeartbeatResponse(
    val profileVersion: Long,
    val serverTime: String,
)
