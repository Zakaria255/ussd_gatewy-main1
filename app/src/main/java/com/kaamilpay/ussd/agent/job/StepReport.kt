package com.kaamilpay.ussd.agent.job

import com.kaamilpay.ussd.agent.api.ApiResult
import com.kaamilpay.ussd.agent.api.DeviceGateway
import com.kaamilpay.ussd.agent.api.Instants
import com.kaamilpay.ussd.agent.api.Job
import com.kaamilpay.ussd.agent.api.StepOutcome
import com.kaamilpay.ussd.agent.api.StepResultRequest
import com.kaamilpay.ussd.agent.api.StepVerdict
import com.kaamilpay.ussd.agent.config.Backoff
import com.kaamilpay.ussd.agent.config.Clock
import com.kaamilpay.ussd.agent.config.LocalTimings
import com.kaamilpay.ussd.agent.log.AgentLog
import kotlinx.coroutines.delay
import kotlin.time.Duration

/** What one step produced: the raw outcome and, for `SCREEN`, the screen text (U-DEV.05). */
data class StepReport(val stepNumber: Int, val outcome: StepOutcome, val screenText: String?) {
    override fun toString(): String = "StepReport(stepNumber=$stepNumber, outcome=$outcome)"
}

/** How a report ended: the gateway's verdict, a refusal, or no answer within the retry limit. */
sealed interface ReportDelivery {
    data class Answered(val verdict: StepVerdict) : ReportDelivery
    data class Refused(val code: String) : ReportDelivery
    data object Undeliverable : ReportDelivery
}

/**
 * Sends a step report (U-DEV.05) and retries **the same body** while the gateway cannot be reached, for at most
 * [retryLimit] (`ussdStepTimeoutSeconds` × 2, Pu7-D-9). A retried report is safe: the gateway answers an exact
 * repeat with its first verdict (u3 R-8). The step itself is never executed again.
 */
class StepReporter(
    private val gateway: DeviceGateway,
    private val clock: Clock,
    private val retryLimit: () -> Duration,
) {
    suspend fun report(job: Job, report: StepReport): ReportDelivery {
        val request = StepResultRequest(
            attemptNumber = job.attemptNumber,
            outcome = report.outcome,
            screenText = report.screenText,
            reportedAt = Instants.format(clock.nowMillis()),
        )
        val deadline = clock.nowMillis() + retryLimit().inWholeMilliseconds
        val backoff = Backoff(LocalTimings.stepReportRetryFirst, LocalTimings.stepReportRetryMax)
        while (true) {
            val result = gateway.reportStep(job.transactionId, report.stepNumber, request)
            when (result) {
                is ApiResult.Success -> return ReportDelivery.Answered(result.data)
                is ApiResult.GatewayError -> if (!result.isRetryable) return ReportDelivery.Refused(result.code)
                is ApiResult.NetworkError -> Unit
            }
            if (clock.nowMillis() >= deadline) {
                return ReportDelivery.Undeliverable
            }
            AgentLog.warn(TAG, "Step ${report.stepNumber} of ${job.transactionReference} not delivered; retrying")
            delay(backoff.next())
        }
    }

    private companion object {
        const val TAG = "StepReporter"
    }
}
