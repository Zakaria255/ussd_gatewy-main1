package com.kaamilpay.ussd.agent.guard

import com.kaamilpay.ussd.agent.api.ApiResult
import com.kaamilpay.ussd.agent.api.GatewayClientFactory
import com.kaamilpay.ussd.agent.api.JobResponse
import com.kaamilpay.ussd.agent.config.Clock
import com.kaamilpay.ussd.agent.config.DeviceSettingsStore
import com.kaamilpay.ussd.agent.data.AgentDatabase
import com.kaamilpay.ussd.agent.data.RoomEventRecorder
import com.kaamilpay.ussd.agent.job.JobAborter
import com.kaamilpay.ussd.agent.job.JobLoop
import com.kaamilpay.ussd.agent.job.JobProgress
import com.kaamilpay.ussd.agent.job.JobProgressListener
import com.kaamilpay.ussd.agent.job.JobRunner
import com.kaamilpay.ussd.agent.job.StartupRecovery
import com.kaamilpay.ussd.agent.job.StepExecutor
import com.kaamilpay.ussd.agent.job.StepReporter
import com.kaamilpay.ussd.agent.job.UssdSession
import com.kaamilpay.ussd.agent.service.AgentStateStore
import com.kaamilpay.ussd.agent.sms.SmsOutbox
import com.kaamilpay.ussd.agent.support.FakeDeviceGateway
import com.kaamilpay.ussd.agent.support.FakeUssdDriver
import com.kaamilpay.ussd.agent.support.InMemoryKeyValueStore
import com.kaamilpay.ussd.agent.support.JobRig
import com.kaamilpay.ussd.agent.support.RecordingLog
import com.kaamilpay.ussd.agent.support.TestDatabases
import com.kaamilpay.ussd.agent.support.TestJobs
import com.kaamilpay.ussd.agent.support.TestProfiles
import com.kaamilpay.ussd.agent.ui.status.StatusUiState
import com.kaamilpay.ussd.agent.ussd.ScreenRead
import com.kaamilpay.ussd.agent.ussd.UssdCoordinator
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.time.Duration.Companion.seconds

/**
 * AC-14 (Pu7-D-12, UD-11): after a full pay-out with a PIN, the PIN appears in no `AgentLog` line, no Room table and
 * no state the screens are given (every status the job went through, and the activity lines).
 */
@RunWith(RobolectricTestRunner::class)
class SecretLeakTest {

    private val pin = TestJobs.PIN
    private lateinit var database: AgentDatabase
    private lateinit var log: RecordingLog

    @Before
    fun open() {
        database = TestDatabases.inMemory()
        log = RecordingLog().install()
    }

    @After
    fun close() {
        database.close()
    }

    @Test
    fun thePinOfAFullPayoutIsInNoLogNoTableAndNoScreenState() = runBlocking {
        val clock = Clock.SYSTEM
        val gateway = FakeDeviceGateway()
        val settings = DeviceSettingsStore(InMemoryKeyValueStore(), GatewayClientFactory.json)
        settings.save(TestProfiles.full())
        val outbox = SmsOutbox(database.smsOutboxDao(), clock)
        outbox.store("192", "Waxaad \$5 ka heshay", clock.nowMillis())
        val screens = TestJobs.evcPayoutScreens.map { ScreenRead.Screen(it) }.toTypedArray()
        val driver = FakeUssdDriver(*screens)
        val agentState = AgentStateStore()
        val seenStates = mutableListOf<String>()
        val progress = object : JobProgressListener {
            override fun onStep(progress: JobProgress) {
                agentState.onStep(progress)
                seenStates.add(screenState(settings, agentState).toString())
            }

            override fun onJobEnded() {
                agentState.onJobEnded()
                seenStates.add(screenState(settings, agentState).toString())
            }
        }
        val recorder = RoomEventRecorder(database.eventLogDao(), clock)
        val aborter = JobAborter(gateway, recorder)
        val runner = JobRunner(
            StepExecutor(driver) { 20.seconds },
            StepReporter(gateway, clock) { 40.seconds },
            aborter,
            { UssdSession(driver) },
            recorder,
            progress,
        )
        val loop = JobLoop(gateway, UssdCoordinator(), driver, settings, StartupRecovery(gateway, aborter), runner, aborter)
        gateway.claimHandler = { ApiResult.Success(JobResponse(TestJobs.evcPayout())) }
        gateway.reportHandler = { step, request -> ApiResult.Success(JobRig.verdictFor(step, request.outcome, 9)) }

        loop.claimOnce()

        assertTrue("the PIN was typed twice", driver.calls.count { it == "send $pin" } == 2)
        assertTrue("the job wrote activity lines", database.eventLogDao().all().isNotEmpty())
        assertNoPin("AgentLog", log.lines.joinToString("\n"))
        assertNoPin("event_log", database.eventLogDao().all().joinToString("\n"))
        assertNoPin("sms_outbox", database.smsOutboxDao().oldestPending(100).joinToString("\n") { it.messageText + it.senderId })
        assertNoPin("status screen states", seenStates.joinToString("\n"))
        assertNoPin("a job printed by mistake", TestJobs.evcPayout().toString())
    }

    private fun screenState(settings: DeviceSettingsStore, agentState: AgentStateStore) =
        StatusUiState.from(null, settings.current, agentState.state.value, 1, jobsPaused = false, smsPaused = false)

    private fun assertNoPin(where: String, text: String) {
        assertFalse("the PIN appears in $where", text.contains(pin))
    }
}
