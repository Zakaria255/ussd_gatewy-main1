package com.kaamilpay.ussd.agent.service

import com.kaamilpay.ussd.agent.config.DeviceSettingsStore
import com.kaamilpay.ussd.agent.sms.SmsOutbox
import com.kaamilpay.ussd.agent.ussd.UssdCoordinator
import com.kaamilpay.ussd.agent.ussd.UssdDriver

/**
 * The readiness the heartbeat reports (U-DEV.02). A capability the operator paused on the phone counts as not ready
 * (Pu7-D-14); USSD is ready while our own job holds the dialog, or when the driver could start one (AC-13).
 */
class DeviceStatus(
    private val settings: DeviceSettingsStore,
    private val driver: UssdDriver,
    private val coordinator: UssdCoordinator,
    private val outbox: SmsOutbox,
    private val hasSmsPermission: () -> Boolean,
    private val batteryPercent: () -> Int?,
) {
    fun isUssdReady(): Boolean {
        val profile = settings.current ?: return false
        if (!profile.canRunJobs || settings.jobsPaused.value) {
            return false
        }
        return coordinator.isBusy || driver.isReady()
    }

    fun isSmsReady(): Boolean {
        val profile = settings.current ?: return false
        return profile.forwardsSms && !settings.smsPaused.value && hasSmsPermission()
    }

    fun battery(): Int? = batteryPercent()

    suspend fun pendingSmsCount(): Int = outbox.pendingCount()
}
