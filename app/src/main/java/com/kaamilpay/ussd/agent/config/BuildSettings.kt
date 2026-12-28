package com.kaamilpay.ussd.agent.config

import com.kaamilpay.ussd.agent.BuildConfig

/**
 * What the build decides (Pu7-D-2, S-13.6): the gateway address and the app version the phone reports on
 * U-AUTH.01 and U-DEV.02. The address comes from `local.properties` (debug) or `gradle.properties` (release, https only).
 */
object BuildSettings {
    val gatewayBaseUrl: String = BuildConfig.GATEWAY_BASE_URL
    val appVersion: String = BuildConfig.VERSION_NAME
    val isDebugBuild: Boolean = BuildConfig.DEBUG
}
