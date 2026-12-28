package com.kaamilpay.ussd.agent.job

import com.kaamilpay.ussd.agent.api.AbortReason
import com.kaamilpay.ussd.agent.api.ApiResult
import com.kaamilpay.ussd.agent.api.DeviceGateway
import com.kaamilpay.ussd.agent.api.Job
import com.kaamilpay.ussd.agent.config.Backoff
import com.kaamilpay.ussd.agent.config.LocalTimings
import com.kaamilpay.ussd.agent.log.AgentLog
import kotlinx.coroutines.delay

/**
 * Never resume, never re-dial (UD-9, Pu7-D-10, AC-11): when the job loop starts (app start, reboot, crash, a new
 * sign-in) the phone asks the gateway what it was doing (U-DEV.06). A job held from before is reported as
 * `APP_RESTARTED` (U-DEV.07) — the USSD dialog is not touched — and only then may the loop claim.
 */
class StartupRecovery(
    private val gateway: DeviceGateway,
    private val aborter: JobAborter,
) {
    /** Returns once the gateway confirmed that the phone holds no job; waits through network failures. */
    suspend fun recover() {
        val backoff = Backoff(LocalTimings.gatewayRetryFirst, LocalTimings.gatewayRetryMax)
        while (true) {
            when (val result = gateway.currentJob()) {
                is ApiResult.Success -> {
                    abortHeldJob(result.data.job)
                    return
                }
                is ApiResult.GatewayError -> if (!result.isRetryable) {
                    AgentLog.warn(TAG, "Current job not readable (${result.code}); nothing to recover")
                    return
                }
                is ApiResult.NetworkError -> Unit
            }
            delay(backoff.next())
        }
    }

    private suspend fun abortHeldJob(job: Job?) {
        if (job == null) {
            return
        }
        AgentLog.warn(TAG, "The phone held ${job.transactionReference} before this start; reporting APP_RESTARTED")
        aborter.abortUntilAnswered(job, AbortReason.APP_RESTARTED, "The agent app restarted during the job")
    }

    private companion object {
        const val TAG = "StartupRecovery"
    }
}
