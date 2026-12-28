package com.kaamilpay.ussd.agent.job

import com.kaamilpay.ussd.agent.api.AbortReason
import com.kaamilpay.ussd.agent.api.ApiResult
import com.kaamilpay.ussd.agent.api.JobResponse
import com.kaamilpay.ussd.agent.support.JobRig
import com.kaamilpay.ussd.agent.support.TestJobs
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

/** AC-11: at start the held job is aborted as APP_RESTARTED, the driver is never called, and only then the loop claims. */
class StartupRecoveryTest {

    @Test
    fun `a job held from before the start is aborted, never resumed, and only then the phone claims`() = runTest {
        val rig = JobRig(this)
        rig.gateway.currentHandler = { ApiResult.Success(JobResponse(TestJobs.evcPayout(nextStepNumber = 4))) }

        backgroundScope.launch { rig.loop.run() }
        runCurrent()

        assertEquals(listOf("current", "abort 501 APP_RESTARTED", "claim"), rig.gateway.calls.take(3))
        assertEquals(AbortReason.APP_RESTARTED, rig.gateway.abortRequests.single().reasonCode)
        assertEquals(emptyList<String>(), rig.driver.calls, "the dialog is not touched")
    }

    @Test
    fun `without a held job the phone claims straight away`() = runTest {
        val rig = JobRig(this)

        backgroundScope.launch { rig.loop.run() }
        runCurrent()

        assertEquals(listOf("current", "claim"), rig.gateway.calls.take(2))
    }

    @Test
    fun `no claim happens before the gateway answered the current-job question`() = runTest {
        val rig = JobRig(this)
        var failuresLeft = 3
        rig.gateway.currentHandler = {
            if (failuresLeft > 0) {
                failuresLeft--
                ApiResult.NetworkError("ConnectException")
            } else {
                ApiResult.Success(JobResponse(null))
            }
        }

        backgroundScope.launch { rig.loop.run() }
        advanceTimeBy(34_000)

        assertEquals(listOf("current", "current", "current"), rig.gateway.calls)
        advanceTimeBy(2_000)
        assertEquals(listOf("current", "current", "current", "current", "claim"), rig.gateway.calls.take(5))
    }

    @Test
    fun `the restart abort is repeated until the gateway answers, and only then the phone claims`() = runTest {
        val rig = JobRig(this)
        rig.gateway.currentHandler = { ApiResult.Success(JobResponse(TestJobs.evcPayout())) }
        var failuresLeft = 2
        rig.gateway.abortHandler = {
            if (failuresLeft > 0) {
                failuresLeft--
                ApiResult.NetworkError("ConnectException")
            } else {
                ApiResult.Success(com.kaamilpay.ussd.agent.api.AbortResponse("QUEUED"))
            }
        }

        backgroundScope.launch { rig.loop.run() }
        advanceTimeBy(16_000)

        val calls = rig.gateway.calls
        assertEquals(listOf("current", "abort 501 APP_RESTARTED", "abort 501 APP_RESTARTED", "abort 501 APP_RESTARTED", "claim"), calls.take(5))
        assertTrue(rig.driver.calls.isEmpty())
    }
}
