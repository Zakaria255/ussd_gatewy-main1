package com.kaamilpay.ussd.agent.api

import kotlinx.serialization.Serializable

/** U-DEV.04 and U-DEV.06 response `{job: Job | null}`. */
@Serializable
data class JobResponse(
    val job: Job? = null,
)

/** Contract §7.0 `Job`. It lives only in memory and is dropped when the job ends (Pu7-D-10, Pu7-D-12). */
@Serializable
data class Job(
    val transactionId: Long,
    val transactionReference: String,
    val type: String,
    val attemptNumber: Int,
    val providerCode: String,
    val steps: List<JobStep>,
    val nextStepNumber: Int? = null,
)

/** Contract §7.0 `JobStep`. `inputValue` holds the PIN in clear for `INPUT_PIN`: never printed (`toString`). */
@Serializable
data class JobStep(
    val stepNumber: Int,
    val stepType: String,
    val inputValue: String? = null,
    val isSecret: Boolean,
) {
    override fun toString(): String {
        val shown = if (isSecret) "••••" else inputValue
        return "JobStep(stepNumber=$stepNumber, stepType=$stepType, inputValue=$shown)"
    }
}

/** The step types of contract §7.0. */
object StepTypes {
    const val DIAL = "DIAL"
    const val INPUT = "INPUT"
    const val INPUT_PIN = "INPUT_PIN"
    const val READ_RESULT = "READ_RESULT"
    const val READ_AND_CANCEL = "READ_AND_CANCEL"
}

/** U-DEV.05 `outcome`. */
enum class StepOutcome {
    SCREEN,
    NO_SCREEN,
    DIAL_FAILED,
    SESSION_CLOSED,
    INPUT_REJECTED,
}

/** U-DEV.05 request. `screenText` only with `SCREEN`, else null. */
@Serializable
data class StepResultRequest(
    val attemptNumber: Int,
    val outcome: StepOutcome,
    val screenText: String?,
    val reportedAt: String?,
)

/** Contract §7.0 `StepVerdict` (U-DEV.05 response). */
@Serializable
data class StepVerdict(
    val stepNumber: Int,
    val verdict: String,
    val nextAction: String,
    val nextStepNumber: Int? = null,
    val transactionStatus: String,
) {
    val isContinue: Boolean
        get() = nextAction == NEXT_ACTION_CONTINUE && nextStepNumber != null

    companion object {
        const val NEXT_ACTION_CONTINUE = "CONTINUE"
    }
}

/** U-DEV.07 `reasonCode`. */
enum class AbortReason {
    APP_RESTARTED,
    USSD_NOT_READY,
    SIM_ERROR,
    OPERATOR_STOPPED,
    OTHER,
}

/** U-DEV.07 request. */
@Serializable
data class AbortRequest(
    val attemptNumber: Int,
    val reasonCode: AbortReason,
    val detail: String?,
)

/** U-DEV.07 response `{transactionStatus}`. */
@Serializable
data class AbortResponse(
    val transactionStatus: String,
)
