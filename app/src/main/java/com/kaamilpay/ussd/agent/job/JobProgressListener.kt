package com.kaamilpay.ussd.agent.job

/**
 * What the status screen may know about the running job (Pu7-D-14): type, reference, step n of m. Never the
 * step's input value (the PIN) and never a screen text.
 */
data class JobProgress(
    val type: String,
    val reference: String,
    val stepNumber: Int,
    val stepCount: Int,
)

interface JobProgressListener {
    fun onStep(progress: JobProgress)
    fun onJobEnded()
}
