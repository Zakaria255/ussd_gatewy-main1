package com.kaamilpay.ussd.agent.job

import com.kaamilpay.ussd.agent.api.AbortReason
import com.kaamilpay.ussd.agent.api.ApiResult
import com.kaamilpay.ussd.agent.api.DeviceGateway
import com.kaamilpay.ussd.agent.api.Job
import com.kaamilpay.ussd.agent.config.Backoff
import com.kaamilpay.ussd.agent.config.DeviceSettingsStore
import com.kaamilpay.ussd.agent.config.LocalTimings
import com.kaamilpay.ussd.agent.log.AgentLog
import com.kaamilpay.ussd.agent.ussd.UssdCoordinator
import com.kaamilpay.ussd.agent.ussd.UssdDriver
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlin.time.Duration.Companion.seconds

/**
 * Claims and runs jobs one at a time (U-DEV.04, Pu7-D-11, S-13.3). It starts with [StartupRecovery], then claims every
 * `claimPollSeconds` while the phone may run jobs: the profile grants a job type, the operator did not pause jobs
 * on the phone, and the driver is ready. After a job it claims again at once. A claimed job that does not start at
 * step 1 was begun earlier and is given up, never continued (Pu7-D-10).
 */
class JobLoop(
    private val gateway: DeviceGateway,
    private val coordinator: UssdCoordinator,
    private val driver: UssdDriver,
    private val settings: DeviceSettingsStore,
    private val recovery: StartupRecovery,
    private val runner: JobRunner,
    private val aborter: JobAborter,
) {
    enum class ClaimResult { NOT_READY, NO_JOB, RAN_JOB, FAILED }

    private val backoff = Backoff(LocalTimings.gatewayRetryFirst, LocalTimings.gatewayRetryMax)

    suspend fun run() {
        recovery.recover()
        while (currentCoroutineContext().isActive) {
            when (claimOnce()) {
                ClaimResult.RAN_JOB -> backoff.reset()
                ClaimResult.NO_JOB, ClaimResult.NOT_READY -> waitForNextClaim()
                ClaimResult.FAILED -> delay(backoff.next())
            }
        }
    }

    /** The phone may claim now (AC-13: never while the driver is not ready). */
    fun canClaim(): Boolean {
        val profile = settings.current ?: return false
        return profile.canRunJobs && !settings.jobsPaused.value && driver.isReady()
    }

    /** One claim under the SIM mutex, and the job it returned. */
    suspend fun claimOnce(): ClaimResult = coordinator.withSession { claimWhileHoldingSim() }

    private suspend fun claimWhileHoldingSim(): ClaimResult {
        if (!canClaim()) {
            return ClaimResult.NOT_READY
        }
        return when (val result = gateway.claimJob()) {
            is ApiResult.Success -> runClaimed(result.data.job)
            is ApiResult.GatewayError -> claimFailed("gateway answered ${result.code}")
            is ApiResult.NetworkError -> claimFailed("no connection (${result.reason})")
        }
    }

    private suspend fun runClaimed(job: Job?): ClaimResult {
        if (job == null) {
            return ClaimResult.NO_JOB
        }
        if (job.nextStepNumber != FIRST_STEP) {
            AgentLog.warn(TAG, "Claim returned ${job.transactionReference} at step ${job.nextStepNumber}; not resumed")
            aborter.abortUntilAnswered(job, AbortReason.OTHER, "The claim returned a job already in progress")
            return ClaimResult.RAN_JOB
        }
        runner.run(job)
        return ClaimResult.RAN_JOB
    }

    private fun claimFailed(reason: String): ClaimResult {
        AgentLog.warn(TAG, "Claim failed: $reason")
        return ClaimResult.FAILED
    }

    private suspend fun waitForNextClaim() {
        backoff.reset()
        val claimPollSeconds = settings.current?.settings?.claimPollSeconds ?: return delay(LocalTimings.gatewayRetryMax)
        delay(claimPollSeconds.coerceAtLeast(1).seconds)
    }

    private companion object {
        const val TAG = "JobLoop"
        const val FIRST_STEP = 1
    }
}
