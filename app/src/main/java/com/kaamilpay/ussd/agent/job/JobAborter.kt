package com.kaamilpay.ussd.agent.job

import com.kaamilpay.ussd.agent.api.AbortReason
import com.kaamilpay.ussd.agent.api.AbortRequest
import com.kaamilpay.ussd.agent.api.ApiResult
import com.kaamilpay.ussd.agent.api.DeviceGateway
import com.kaamilpay.ussd.agent.api.Job
import com.kaamilpay.ussd.agent.api.isRetryable
import com.kaamilpay.ussd.agent.config.Backoff
import com.kaamilpay.ussd.agent.config.ContractLimits
import com.kaamilpay.ussd.agent.config.LocalTimings
import com.kaamilpay.ussd.agent.data.EventKinds
import com.kaamilpay.ussd.agent.data.EventRecorder
import com.kaamilpay.ussd.agent.log.AgentLog
import kotlinx.coroutines.delay

/**
 * Tells the gateway the phone gives a job up (U-DEV.07). The gateway decides what happens to it (queued again,
 * failed or manual review by the commit-step rule, UD-9); the phone never tries the job again itself.
 */
class JobAborter(
    private val gateway: DeviceGateway,
    private val recorder: EventRecorder,
) {
    /** Keeps asking, with back-off up to 60 s, until the gateway answers (start-up, lost reports). */
    suspend fun abortUntilAnswered(job: Job, reason: AbortReason, detail: String) {
        val backoff = Backoff(LocalTimings.gatewayRetryFirst, LocalTimings.gatewayRetryMax)
        while (true) {
            val result = gateway.abortJob(job.transactionId, request(job, reason, detail))
            if (!result.isRetryable) {
                record(job, reason, result)
                return
            }
            delay(backoff.next())
        }
    }

    /** One attempt only: after the gateway refused a report, the job is over for this phone anyway. */
    suspend fun abortOnce(job: Job, reason: AbortReason, detail: String) {
        val result = gateway.abortJob(job.transactionId, request(job, reason, detail))
        record(job, reason, result)
    }

    private fun request(job: Job, reason: AbortReason, detail: String) = AbortRequest(
        attemptNumber = job.attemptNumber,
        reasonCode = reason,
        detail = detail.take(ContractLimits.ABORT_DETAIL_MAX_CHARS),
    )

    private suspend fun record(job: Job, reason: AbortReason, result: ApiResult<*>) {
        val answer = when (result) {
            is ApiResult.Success -> "accepted"
            is ApiResult.GatewayError -> "refused ${result.code}"
            is ApiResult.NetworkError -> "not delivered"
        }
        AgentLog.info(TAG, "Abort ${job.transactionReference} ($reason): $answer")
        recorder.record(EventKinds.JOB, "${job.type} ${job.transactionReference} given up ($reason), $answer")
    }

    private companion object {
        const val TAG = "JobAborter"
    }
}
