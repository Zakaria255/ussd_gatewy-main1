package com.kaamilpay.ussd.agent.support

import com.kaamilpay.ussd.agent.api.ApiResult
import com.kaamilpay.ussd.agent.api.GatewayClientFactory
import com.kaamilpay.ussd.agent.api.StepOutcome
import com.kaamilpay.ussd.agent.api.StepVerdict
import com.kaamilpay.ussd.agent.config.Clock
import com.kaamilpay.ussd.agent.config.DeviceSettingsStore
import com.kaamilpay.ussd.agent.data.EventRecorder
import com.kaamilpay.ussd.agent.job.JobAborter
import com.kaamilpay.ussd.agent.job.JobLoop
import com.kaamilpay.ussd.agent.job.JobProgress
import com.kaamilpay.ussd.agent.job.JobProgressListener
import com.kaamilpay.ussd.agent.job.JobRunner
import com.kaamilpay.ussd.agent.job.StartupRecovery
import com.kaamilpay.ussd.agent.job.StepExecutor
import com.kaamilpay.ussd.agent.job.StepReporter
import com.kaamilpay.ussd.agent.job.UssdSession
import com.kaamilpay.ussd.agent.ussd.UssdCoordinator
import kotlinx.coroutines.test.TestScope
import java.util.Collections
import kotlin.time.Duration.Companion.seconds

/**
 * The job classes wired as `AgentGraph` wires them, on the virtual clock of a [TestScope], with a fake driver and a
 * fake gateway. The default gateway answers CONTINUE to every step and STOP after the job's last one.
 */
class JobRig(scope: TestScope, val driver: FakeUssdDriver = FakeUssdDriver()) {
    val gateway = FakeDeviceGateway()
    val clock = Clock { scope.testScheduler.currentTime }
    val events: MutableList<String> = Collections.synchronizedList(mutableListOf())
    val progress: MutableList<JobProgress?> = Collections.synchronizedList(mutableListOf())
    val settings = DeviceSettingsStore(InMemoryKeyValueStore(), GatewayClientFactory.json)
    private val recorder = EventRecorder { kind, summary -> events.add("$kind $summary") }
    private val progressListener = object : JobProgressListener {
        override fun onStep(progress: JobProgress) {
            this@JobRig.progress.add(progress)
        }

        override fun onJobEnded() {
            progress.add(null)
        }
    }

    val aborter = JobAborter(gateway, recorder)
    val executor = StepExecutor(driver) { stepTimeoutSeconds().seconds }
    val reporter = StepReporter(gateway, clock) { (stepTimeoutSeconds() * 2).seconds }
    val runner = JobRunner(executor, reporter, aborter, { UssdSession(driver) }, recorder, progressListener)
    val coordinator = UssdCoordinator()
    val recovery = StartupRecovery(gateway, aborter)
    val loop = JobLoop(gateway, coordinator, driver, settings, recovery, runner, aborter)

    init {
        settings.save(TestProfiles.full())
        stopAfterStep(Int.MAX_VALUE)
    }

    fun stepTimeoutSeconds(): Int = settings.current!!.settings.ussdStepTimeoutSeconds

    /** CONTINUE for every screen up to [lastStep], STOP with SUCCESS there, STOP for every outcome without a screen. */
    fun stopAfterStep(lastStep: Int) {
        gateway.reportHandler = { step, request ->
            driver.calls.add("report $step ${request.outcome}")
            ApiResult.Success(verdictFor(step, request.outcome, lastStep))
        }
    }

    companion object {
        fun verdictFor(step: Int, outcome: StepOutcome, lastStep: Int): StepVerdict {
            if (outcome != StepOutcome.SCREEN) {
                return StepVerdict(step, "UNKNOWN", "STOP", null, "QUEUED")
            }
            if (step >= lastStep) {
                return StepVerdict(step, "SUCCESS", "STOP", null, "COMPLETED")
            }
            return StepVerdict(step, "PROMPT", "CONTINUE", step + 1, "RUNNING")
        }
    }
}
