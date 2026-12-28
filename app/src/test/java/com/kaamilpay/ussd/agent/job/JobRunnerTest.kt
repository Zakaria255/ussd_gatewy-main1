package com.kaamilpay.ussd.agent.job

import com.kaamilpay.ussd.agent.api.AbortReason
import com.kaamilpay.ussd.agent.api.ApiResult
import com.kaamilpay.ussd.agent.api.JobStep
import com.kaamilpay.ussd.agent.api.StepOutcome
import com.kaamilpay.ussd.agent.api.StepVerdict
import com.kaamilpay.ussd.agent.support.FakeUssdDriver
import com.kaamilpay.ussd.agent.support.JobRig
import com.kaamilpay.ussd.agent.support.TestJobs
import com.kaamilpay.ussd.agent.ussd.InputResult
import com.kaamilpay.ussd.agent.ussd.ScreenRead
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

/** AC-7 … AC-10 and AC-12: the job runner executes, reports raw outcomes, obeys the verdict, never re-executes. */
class JobRunnerTest {

    private val pin = TestJobs.PIN

    @Test
    fun `AC-7 a nine-step pay-out runs in order, reports every screen and stops on the final verdict`() = runTest {
        val screens = TestJobs.evcPayoutScreens.map { ScreenRead.Screen(it) }.toTypedArray()
        val rig = JobRig(this, FakeUssdDriver(*screens))
        rig.stopAfterStep(9)

        rig.runner.run(TestJobs.evcPayout())

        val expected = listOf(
            "dial *712#", "read", "report 1 SCREEN",
            "send $pin", "read", "report 2 SCREEN",
            "send 2", "read", "report 3 SCREEN",
            "send 618359265", "read", "report 4 SCREEN",
            "send 1", "read", "report 5 SCREEN",
            "send 10", "read", "report 6 SCREEN",
            "send $pin", "read", "report 7 SCREEN",
            "send 1", "read", "report 8 SCREEN",
            "report 9 SCREEN",
            "cancel",
        )
        assertEquals(expected, rig.driver.calls)
        val reportedTexts = rig.gateway.stepRequests.map { it.second.screenText }
        assertEquals(TestJobs.evcPayoutScreens + TestJobs.evcPayoutScreens.last(), reportedTexts)
        assertTrue(rig.gateway.stepRequests.all { it.second.attemptNumber == 1 })
        assertEquals(null, rig.progress.last(), "the status screen is told the job ended")
    }

    @Test
    fun `AC-8 a STOP after step 3 ends the job with only the cancel`() = runTest {
        val screens = TestJobs.evcPayoutScreens.map { ScreenRead.Screen(it) }.toTypedArray()
        val rig = JobRig(this, FakeUssdDriver(*screens))
        rig.stopAfterStep(3)

        rig.runner.run(TestJobs.evcPayout())

        val afterStep3 = rig.driver.calls.dropWhile { it != "report 3 SCREEN" }.drop(1)
        assertEquals(listOf("cancel"), afterStep3)
    }

    @Test
    fun `AC-9 a timeout reports NO_SCREEN without the text of an earlier screen`() = runTest {
        val rig = JobRig(this, FakeUssdDriver(ScreenRead.Screen("Fadlan Geli PIN-kaaga"), ScreenRead.Screen("SCREEN A")))
        rig.stopAfterStep(9)

        rig.runner.run(TestJobs.evcPayout())

        val step2 = rig.gateway.stepRequests[1].second
        val step3 = rig.gateway.stepRequests[2].second
        assertEquals("SCREEN A", step2.screenText)
        assertEquals(StepOutcome.NO_SCREEN, step3.outcome)
        assertNull(step3.screenText)
        assertEquals("cancel", rig.driver.calls.last())
    }

    @Test
    fun `AC-9 a dial failure reports DIAL_FAILED and reads nothing`() = runTest {
        val rig = JobRig(this)
        rig.driver.dialWorks = false

        rig.runner.run(TestJobs.evcPayout())

        assertEquals(listOf("dial *712#", "report 1 DIAL_FAILED", "cancel"), rig.driver.calls)
        assertNull(rig.gateway.stepRequests.single().second.screenText)
    }

    @Test
    fun `AC-9 a vanished dialog reports SESSION_CLOSED`() = runTest {
        val rig = JobRig(this, FakeUssdDriver(ScreenRead.Screen("Fadlan Geli PIN-kaaga"), ScreenRead.DialogClosed))
        rig.stopAfterStep(9)

        rig.runner.run(TestJobs.evcPayout())

        assertEquals(StepOutcome.SESSION_CLOSED, rig.gateway.stepRequests[1].second.outcome)
    }

    @Test
    fun `no dialog to type into reports SESSION_CLOSED, a dialog without input field INPUT_REJECTED`() = runTest {
        val closed = JobRig(this, FakeUssdDriver(ScreenRead.Screen("Fadlan Geli PIN-kaaga")))
        closed.driver.inputResult = InputResult.NO_DIALOG
        closed.runner.run(TestJobs.evcPayout())
        assertEquals(StepOutcome.SESSION_CLOSED, closed.gateway.stepRequests[1].second.outcome)

        val rejected = JobRig(this, FakeUssdDriver(ScreenRead.Screen("Fadlan Geli PIN-kaaga")))
        rejected.driver.inputResult = InputResult.REJECTED
        rejected.runner.run(TestJobs.evcPayout())
        assertEquals(StepOutcome.INPUT_REJECTED, rejected.gateway.stepRequests[1].second.outcome)
    }

    @Test
    fun `AC-10 READ_AND_CANCEL reports the last screen, then cancels, and never presses send`() = runTest {
        val name = "Ma hubtaa inaad u dirtid: CALI JAMA (907000111)? Fadlan Geli PIN-kaaga"
        val rig = JobRig(this, FakeUssdDriver(ScreenRead.Screen(name)))
        rig.stopAfterStep(2)

        rig.runner.run(TestJobs.sahalNameCheck())

        assertEquals(listOf("dial *883*907000111*1#", "read", "report 1 SCREEN", "report 2 SCREEN", "cancel"), rig.driver.calls)
        assertEquals(name, rig.gateway.stepRequests[1].second.screenText)
        assertTrue(rig.driver.calls.none { it.startsWith("send") })
    }

    @Test
    fun `AC-10 READ_RESULT sends nothing and reads nothing`() = runTest {
        val screens = TestJobs.evcPayoutScreens.map { ScreenRead.Screen(it) }.toTypedArray()
        val rig = JobRig(this, FakeUssdDriver(*screens))
        rig.stopAfterStep(9)

        rig.runner.run(TestJobs.evcPayout())

        val afterStep8 = rig.driver.calls.dropWhile { it != "report 8 SCREEN" }.drop(1)
        assertEquals(listOf("report 9 SCREEN", "cancel"), afterStep8)
    }

    @Test
    fun `AC-12 a lost report is retried with the identical body and the step is not executed again`() = runTest {
        val screens = TestJobs.evcPayoutScreens.map { ScreenRead.Screen(it) }.toTypedArray()
        val rig = JobRig(this, FakeUssdDriver(*screens))
        var failuresLeft = 2
        rig.gateway.reportHandler = { step, request ->
            rig.driver.calls.add("report $step ${request.outcome}")
            if (step == 3 && failuresLeft > 0) {
                failuresLeft--
                ApiResult.NetworkError("SocketTimeoutException")
            } else {
                ApiResult.Success(JobRig.verdictFor(step, request.outcome, 3))
            }
        }

        rig.runner.run(TestJobs.evcPayout())

        val step3Requests = rig.gateway.stepRequests.filter { it.first == 3 }.map { it.second }
        assertEquals(3, step3Requests.size)
        assertEquals(1, step3Requests.toSet().size, "identical body, reportedAt included")
        assertEquals(1, rig.driver.calls.count { it == "send 2" }, "step 3 typed once")
    }

    @Test
    fun `AC-12 reporting that keeps failing closes the dialog and aborts once the gateway answers`() = runTest {
        val screens = TestJobs.evcPayoutScreens.map { ScreenRead.Screen(it) }.toTypedArray()
        val rig = JobRig(this, FakeUssdDriver(*screens))
        rig.gateway.reportHandler = { step, request ->
            rig.driver.calls.add("report $step ${request.outcome}")
            if (step == 3) ApiResult.NetworkError("UnknownHostException") else ApiResult.Success(JobRig.verdictFor(step, request.outcome, 9))
        }
        var abortFailuresLeft = 2
        rig.gateway.abortHandler = {
            if (abortFailuresLeft > 0) {
                abortFailuresLeft--
                ApiResult.NetworkError("UnknownHostException")
            } else {
                ApiResult.Success(com.kaamilpay.ussd.agent.api.AbortResponse("QUEUED"))
            }
        }

        rig.runner.run(TestJobs.evcPayout())

        val afterStep3Read = rig.driver.calls.dropWhile { it != "send 2" }.drop(2)
        assertTrue(afterStep3Read.all { it == "report 3 SCREEN" || it == "cancel" }, afterStep3Read.toString())
        assertEquals(1, afterStep3Read.count { it == "cancel" })
        assertEquals(3, rig.gateway.abortRequests.size)
        assertEquals(AbortReason.OTHER, rig.gateway.abortRequests.last().reasonCode)
        val reportsAfterLimit = testScheduler.currentTime >= rig.stepTimeoutSeconds() * 2 * 1000L
        assertTrue(reportsAfterLimit, "the report was retried for ussdStepTimeoutSeconds x 2")
        assertTrue(rig.gateway.calls.indexOfLast { it.startsWith("report") } < rig.gateway.calls.indexOfFirst { it.startsWith("abort") })
    }

    @Test
    fun `a refused report ends the job with one abort`() = runTest {
        val rig = JobRig(this, FakeUssdDriver(ScreenRead.Screen("Fadlan Geli PIN-kaaga")))
        rig.gateway.reportHandler = { _, _ -> ApiResult.GatewayError(409, "KPU-4403", "Step out of order") }

        rig.runner.run(TestJobs.evcPayout())

        assertEquals(1, rig.gateway.stepRequests.size)
        assertEquals(1, rig.gateway.abortRequests.size)
        assertEquals(listOf("dial *712#", "read", "cancel"), rig.driver.calls)
    }

    @Test
    fun `an unknown step type is not executed and the job is given up`() = runTest {
        val rig = JobRig(this)
        val job = TestJobs.evcPayout().copy(steps = listOf(JobStep(1, "SWIPE", null, false)))

        rig.runner.run(job)

        assertEquals(listOf("cancel"), rig.driver.calls)
        assertEquals(AbortReason.OTHER, rig.gateway.abortRequests.single().reasonCode)
    }

    @Test
    fun `the gateway's next step number is followed`() = runTest {
        val rig = JobRig(this, FakeUssdDriver(ScreenRead.Screen("A"), ScreenRead.Screen("B")))
        rig.gateway.reportHandler = { step, _ ->
            val verdict = when (step) {
                1 -> StepVerdict(1, "PROMPT", "CONTINUE", 3, "RUNNING")
                else -> StepVerdict(step, "SUCCESS", "STOP", null, "COMPLETED")
            }
            ApiResult.Success(verdict)
        }

        rig.runner.run(TestJobs.evcPayout())

        assertEquals(listOf(1, 3), rig.gateway.stepRequests.map { it.first })
        assertTrue("send $pin" !in rig.driver.calls, "step 2 skipped as the gateway said")
    }
}
