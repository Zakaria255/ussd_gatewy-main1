package com.kaamilpay.ussd.agent.service

import com.kaamilpay.ussd.agent.api.ApiResult
import com.kaamilpay.ussd.agent.api.DeviceGateway
import com.kaamilpay.ussd.agent.api.HeartbeatRequest
import com.kaamilpay.ussd.agent.config.Backoff
import com.kaamilpay.ussd.agent.config.Clock
import com.kaamilpay.ussd.agent.config.DeviceSettingsStore
import com.kaamilpay.ussd.agent.config.LocalTimings
import com.kaamilpay.ussd.agent.log.AgentLog
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlin.time.Duration.Companion.seconds

/**
 * The heartbeat (U-DEV.02, Pu7-D-5): every `heartbeatSeconds` the phone says it is alive and what it can do, with the
 * number of SMS still in its outbox. A different `profileVersion` in the answer reloads the profile (U-DEV.01), and
 * with it the sender list, the intervals and the labels (AC-15). An unreachable gateway backs off to 60 s.
 */
class HeartbeatLoop(
    private val gateway: DeviceGateway,
    private val settings: DeviceSettingsStore,
    private val status: DeviceStatus,
    private val profileLoader: ProfileLoader,
    private val state: AgentStateStore,
    private val clock: Clock,
    private val appVersion: String,
) {
    private val backoff = Backoff(LocalTimings.gatewayRetryFirst, LocalTimings.gatewayRetryMax)

    suspend fun run() {
        while (currentCoroutineContext().isActive) {
            val delivered = beatOnce()
            if (delivered) {
                backoff.reset()
                delay(heartbeatInterval())
            } else {
                delay(backoff.next())
            }
        }
    }

    suspend fun beatOnce(): Boolean {
        val request = HeartbeatRequest(
            appVersion = appVersion,
            batteryPercent = status.battery(),
            isUssdReady = status.isUssdReady(),
            isSmsReady = status.isSmsReady(),
            pendingSmsCount = status.pendingSmsCount(),
        )
        return when (val result = gateway.heartbeat(request)) {
            is ApiResult.Success -> {
                state.markOnline(clock.nowMillis())
                reloadProfileIfChanged(result.data.profileVersion)
                true
            }
            is ApiResult.GatewayError -> offline("gateway answered ${result.code}")
            is ApiResult.NetworkError -> offline("no connection (${result.reason})")
        }
    }

    private suspend fun reloadProfileIfChanged(serverVersion: Long) {
        if (settings.current?.profileVersion == serverVersion) {
            return
        }
        AgentLog.info(TAG, "Profile version changed to $serverVersion; reloading")
        profileLoader.loadOnce()
    }

    private fun offline(reason: String): Boolean {
        AgentLog.warn(TAG, "Heartbeat failed: $reason")
        state.markOffline()
        return false
    }

    private fun heartbeatInterval() = (settings.current?.settings?.heartbeatSeconds ?: 0)
        .coerceAtLeast(1)
        .seconds

    private companion object {
        const val TAG = "Heartbeat"
    }
}
