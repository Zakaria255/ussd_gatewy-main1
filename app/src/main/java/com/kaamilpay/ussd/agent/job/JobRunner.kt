package com.kaamilpay.ussd.agent.job

import com.kaamilpay.ussd.agent.api.AbortReason
import com.kaamilpay.ussd.agent.api.Job
import com.kaamilpay.ussd.agent.api.JobStep
import com.kaamilpay.ussd.agent.api.StepTypes
import com.kaamilpay.ussd.agent.data.EventKinds
import com.kaamilpay.ussd.agent.data.EventRecorder
import com.kaamilpay.ussd.agent.log.AgentLog
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.withContext

/**
 * Runs one claimed job (U-DEV.05, U-DEV.07; Pu7-D-9, UD-10): for each step from `nextStepNumber`, execute it, report
 * the raw outcome, and do what the verdict says. `CONTINUE` goes to the verdict's next step; anything else ends the
 * job. A report that cannot be delivered closes the dialog and aborts the job once the gateway answers; the step is
 * never executed again. The dialog is always closed at the end. The [Job] (and its PIN) is dropped when this returns.
 */
class JobRunner(
    private val executor: StepExecutor,
    private val reporter: StepReporter,
    private val aborter: JobAborter,
    private val sessionFactory: () -> UssdSession,
    private val recorder: EventRecorder,
    private val progress: JobProgressListener,
) {
    suspend fun run(job: Job) {
        val session = sessionFactory()
        AgentLog.info(TAG, "Running ${job.type} ${job.transactionReference}, attempt ${job.attemptNumber}")
        try {
            runSteps(job, session)
        } finally {
            withContext(NonCancellable) {
                session.close()
                progress.onJobEnded()
            }
        }
    }

    private suspend fun runSteps(job: Job, session: UssdSession) {
        var stepNumber: Int? = job.nextStepNumber
        while (stepNumber != null) {
            val step = job.steps.firstOrNull { it.stepNumber == stepNumber }
            if (step == null) {
                aborter.abortOnce(job, AbortReason.OTHER, "Step $stepNumber is not part of the job")
                return
            }
            progress.onStep(JobProgress(job.type, job.transactionReference, step.stepNumber, job.steps.size))
            stepNumber = runStep(job, step, session)
        }
    }

    /** Executes and reports one step; returns the next step number, or null when the job is over. */
    private suspend fun runStep(job: Job, step: JobStep, session: UssdSession): Int? {
        val report = executor.execute(step, session)
        if (report == null) {
            aborter.abortOnce(job, AbortReason.OTHER, "Unknown step type ${step.stepType}")
            return null
        }
        val delivery = reporter.report(job, report)
        if (step.stepType == StepTypes.READ_AND_CANCEL) {
            session.close()
        }
        return when (delivery) {
            is ReportDelivery.Answered -> answered(job, report, delivery)
            is ReportDelivery.Refused -> refused(job, report, delivery)
            ReportDelivery.Undeliverable -> undeliverable(job, report, session)
        }
    }

    private suspend fun answered(job: Job, report: StepReport, delivery: ReportDelivery.Answered): Int? {
        val verdict = delivery.verdict
        record(job, report, "${verdict.verdict} ${verdict.nextAction} (${verdict.transactionStatus})")
        if (!verdict.isContinue) {
            return null
        }
        return verdict.nextStepNumber
    }

    private suspend fun refused(job: Job, report: StepReport, delivery: ReportDelivery.Refused): Int? {
        record(job, report, "refused ${delivery.code}")
        aborter.abortOnce(job, AbortReason.OTHER, "The gateway refused step ${report.stepNumber}: ${delivery.code}")
        return null
    }

    private suspend fun undeliverable(job: Job, report: StepReport, session: UssdSession): Int? {
        record(job, report, "not delivered, dialog closed")
        session.close()
        aborter.abortUntilAnswered(job, AbortReason.OTHER, "The report of step ${report.stepNumber} could not be delivered")
        return null
    }

    private suspend fun record(job: Job, report: StepReport, answer: String) {
        val summary = "${job.type} ${job.transactionReference} step ${report.stepNumber}/${job.steps.size}: " +
            "${report.outcome} → $answer"
        AgentLog.info(TAG, summary)
        recorder.record(EventKinds.JOB, summary)
    }

    private companion object {
        const val TAG = "JobRunner"
    }
}
