package com.kaamilpay.ussd.agent.config

import kotlin.time.Duration
import kotlin.time.Duration.Companion.days
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds

/**
 * The few timings and limits the phone keeps itself, grouped in one place (S-13.6). Everything an operator may change
 * (heartbeat and claim intervals, step timeout, batch size, button labels) comes from the device profile (U-DEV.01,
 * `DeviceSettings`); these are the fixed rules of phase u7 (Pu7-D-7, Pu7-D-9, requirements §6).
 */
object LocalTimings {
    /** SMS outbox retry: 5 s doubling to 5 min (Pu7-D-7). */
    val smsRetryFirst: Duration = 5.seconds
    val smsRetryMax: Duration = 300.seconds

    /** Outbox rows older than this are deleted with a log line (Pu7-D-7). */
    val smsOutboxMaxAge: Duration = 7.days

    /** Heartbeat, profile, claim and abort retries back off to 60 s while the gateway is unreachable (§6). */
    val gatewayRetryFirst: Duration = 5.seconds
    val gatewayRetryMax: Duration = 60.seconds

    /** A failed step report is retried quickly: the USSD dialog is waiting (Pu7-D-9). */
    val stepReportRetryFirst: Duration = 1.seconds
    val stepReportRetryMax: Duration = 8.seconds

    /** How often the accessibility service looks at the USSD dialog while a step waits for a screen. */
    val screenPollInterval: Duration = 200.milliseconds
}

/** Limits taken from the gateway contract (§7) and requirements §6. */
object ContractLimits {
    const val SCREEN_TEXT_MAX_CHARS = 2000
    const val MESSAGE_TEXT_MAX_CHARS = 2000
    const val ABORT_DETAIL_MAX_CHARS = 300
    const val ACTIVITY_EVENTS_KEPT = 200
}
