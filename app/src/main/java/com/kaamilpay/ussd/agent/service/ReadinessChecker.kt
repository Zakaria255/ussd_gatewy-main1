package com.kaamilpay.ussd.agent.service

import android.Manifest
import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.core.content.ContextCompat
import com.kaamilpay.ussd.agent.config.DeviceSettingsStore
import com.kaamilpay.ussd.agent.ussd.UssdAccessibilityService

/**
 * The rows of the set-up checklist (Pu7-D-13). A row is only needed when the profile uses it: SMS for a phone with
 * listeners, phone calls and accessibility for a phone with USSD, notifications on Android 13+.
 */
data class Readiness(
    val needsSms: Boolean,
    val hasSmsPermission: Boolean,
    val needsUssd: Boolean,
    val hasCallPermission: Boolean,
    val isAccessibilityEnabled: Boolean,
    val needsNotificationPermission: Boolean,
    val hasNotificationPermission: Boolean,
    val isBatteryOptimisationIgnored: Boolean,
) {
    val isComplete: Boolean
        get() {
            val smsDone = !needsSms || hasSmsPermission
            val ussdDone = !needsUssd || (hasCallPermission && isAccessibilityEnabled)
            val notificationsDone = !needsNotificationPermission || hasNotificationPermission
            return smsDone && ussdDone && notificationsDone && isBatteryOptimisationIgnored
        }
}

/** Reads the phone's permissions and settings for [Readiness]. */
class ReadinessChecker(
    private val context: Context,
    private val settings: DeviceSettingsStore,
) {
    fun check(): Readiness {
        val profile = settings.current
        return Readiness(
            needsSms = profile?.forwardsSms == true,
            hasSmsPermission = hasSmsPermission(),
            needsUssd = profile?.canRunJobs == true,
            hasCallPermission = isGranted(Manifest.permission.CALL_PHONE),
            isAccessibilityEnabled = isAccessibilityEnabled(),
            needsNotificationPermission = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU,
            hasNotificationPermission = hasNotificationPermission(),
            isBatteryOptimisationIgnored = isBatteryOptimisationIgnored(),
        )
    }

    fun hasSmsPermission(): Boolean = isGranted(Manifest.permission.RECEIVE_SMS)

    /** 0-100, or null when the phone does not say. */
    fun batteryPercent(): Int? {
        val manager = context.getSystemService(BatteryManager::class.java) ?: return null
        val capacity = manager.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
        if (capacity !in 0..FULL_BATTERY) {
            return null
        }
        return capacity
    }

    private fun hasNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            return true
        }
        return isGranted(Manifest.permission.POST_NOTIFICATIONS)
    }

    private fun isAccessibilityEnabled(): Boolean {
        val enabled = Settings.Secure.getString(context.contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES)
            ?: return false
        val ours = ComponentName(context, UssdAccessibilityService::class.java).flattenToString()
        return enabled.split(':').any { it.equals(ours, ignoreCase = true) }
    }

    private fun isBatteryOptimisationIgnored(): Boolean {
        val power = context.getSystemService(PowerManager::class.java) ?: return false
        return power.isIgnoringBatteryOptimizations(context.packageName)
    }

    private fun isGranted(permission: String): Boolean =
        ContextCompat.checkSelfPermission(context, permission) == PackageManager.PERMISSION_GRANTED

    private companion object {
        const val FULL_BATTERY = 100
    }
}
