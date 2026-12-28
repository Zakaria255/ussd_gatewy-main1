package com.kaamilpay.ussd.agent.service

import com.kaamilpay.ussd.agent.api.DeviceProfile
import com.kaamilpay.ussd.agent.config.DeviceSettingsStore
import com.kaamilpay.ussd.agent.job.JobLoop
import com.kaamilpay.ussd.agent.log.AgentLog
import com.kaamilpay.ussd.agent.sms.SmsOutboxSender
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/**
 * The three loops of the foreground service (Pu7-D-5): heartbeat always, the SMS sender when the profile has pay-in
 * listeners, the job loop when it grants a USSD job type (AC-15). A loop starts as soon as the (re)loaded profile
 * grants its capability. A running job loop is never cancelled by a profile change — that could cut a job in the
 * middle; it simply stops claiming (`JobLoop.canClaim`). Everything stops with [stop] (sign-out, service end).
 */
class AgentLoops(
    private val settings: DeviceSettingsStore,
    private val profileLoader: ProfileLoader,
    private val heartbeat: HeartbeatLoop,
    private val smsSender: SmsOutboxSender,
    private val jobLoop: JobLoop,
) {
    private var supervisor: Job? = null
    private var smsLoop: Job? = null
    private var jobsLoop: Job? = null

    val isRunning: Boolean
        get() = supervisor?.isActive == true

    @Synchronized
    fun start(scope: CoroutineScope) {
        if (isRunning) {
            return
        }
        supervisor = scope.launch {
            if (settings.current == null) {
                profileLoader.loadUntilStored()
            }
            launch { heartbeat.run() }
            settings.profile.collect { profile -> startGrantedLoops(this, profile) }
        }
        AgentLog.info(TAG, "Agent loops started")
    }

    @Synchronized
    fun stop() {
        supervisor?.cancel()
        supervisor = null
        smsLoop = null
        jobsLoop = null
        AgentLog.info(TAG, "Agent loops stopped")
    }

    @Synchronized
    private fun startGrantedLoops(scope: CoroutineScope, profile: DeviceProfile?) {
        if (profile == null) {
            return
        }
        if (profile.forwardsSms && smsLoop == null) {
            smsLoop = scope.launch { smsSender.run() }
            AgentLog.info(TAG, "SMS forwarding started")
        }
        if (profile.canRunJobs && jobsLoop == null) {
            jobsLoop = scope.launch { jobLoop.run() }
            AgentLog.info(TAG, "USSD job loop started")
        }
    }

    private companion object {
        const val TAG = "AgentLoops"
    }
}
