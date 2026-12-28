package com.kaamilpay.ussd.agent.service

import com.kaamilpay.ussd.agent.api.ApiResult
import com.kaamilpay.ussd.agent.api.DeviceGateway
import com.kaamilpay.ussd.agent.config.Backoff
import com.kaamilpay.ussd.agent.config.DeviceSettingsStore
import com.kaamilpay.ussd.agent.config.LocalTimings
import com.kaamilpay.ussd.agent.log.AgentLog
import kotlinx.coroutines.delay

/** Loads the device profile (U-DEV.01) into [DeviceSettingsStore]: intervals, labels, capabilities, sender list. */
class ProfileLoader(
    private val gateway: DeviceGateway,
    private val settings: DeviceSettingsStore,
) {
    /** One attempt; true when the profile was stored. */
    suspend fun loadOnce(): Boolean {
        return when (val result = gateway.profile()) {
            is ApiResult.Success -> {
                settings.save(result.data)
                AgentLog.info(TAG, "Profile ${result.data.profileVersion} of ${result.data.deviceCode} loaded")
                true
            }
            is ApiResult.GatewayError -> {
                AgentLog.warn(TAG, "Profile not loaded: ${result.code}")
                false
            }
            is ApiResult.NetworkError -> {
                AgentLog.warn(TAG, "Profile not loaded: no connection (${result.reason})")
                false
            }
        }
    }

    /** Waits, backing off up to 60 s, until the profile is stored (first start without a cached one). */
    suspend fun loadUntilStored() {
        val backoff = Backoff(LocalTimings.gatewayRetryFirst, LocalTimings.gatewayRetryMax)
        while (!loadOnce()) {
            delay(backoff.next())
        }
    }

    private companion object {
        const val TAG = "Profile"
    }
}
