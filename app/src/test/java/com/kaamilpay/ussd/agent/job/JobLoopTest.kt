package com.kaamilpay.ussd.agent.job

import com.kaamilpay.ussd.agent.api.AbortReason
import com.kaamilpay.ussd.agent.api.ApiResult
import com.kaamilpay.ussd.agent.api.JobResponse
import com.kaamilpay.ussd.agent.support.FakeUssdDriver
import com.kaamilpay.ussd.agent.support.JobRig
import com.kaamilpay.ussd.agent.support.TestJobs
import com.kaamilpay.ussd.agent.support.TestProfiles
import com.kaamilpay.ussd.agent.ussd.ScreenRead
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import java.util.concurrent.atomic.AtomicInteger
import kotlin.time.Duration.Companion.seconds

/** AC-13: one USSD session at a time, no claim while not ready; claim pacing from the profile. */
class JobLoopTest {

    @Test
    fun `two claims in parallel run one job at a time`() = runTest {
        val driver = FakeUssdDriver(ScreenRead.Screen("A"), ScreenRead.Screen("B"))
        driver.readTakes = 3.seconds
        val rig = JobRig(this, driver)
        rig.stopAfterStep(1)
        val claims = AtomicInteger()
        rig.gateway.claimHandler = {
            val number = claims.incrementAndGet().toLong()
            ApiResult.Success(JobResponse(TestJobs.sahalNameCheck(transactionId = 600 + number)))
        }

        val results = listOf(async { rig.loop.claimOnce() }, async { rig.loop.claimOnce() }).awaitAll()

        assertEquals(listOf(JobLoop.ClaimResult.RAN_JOB, JobLoop.ClaimResult.RAN_JOB), results)
        assertEquals(1, driver.maxOpenSessions, "never two USSD sessions at once")
        val firstCancel = driver.calls.indexOf("cancel")
        val secondDial = driver.calls.indexOfLast { it.startsWith("dial") }
        assertTrue(firstCancel < secondDial, "the second job dials only after the first dialog was closed")
    }

    @Test
    fun `no claim while the driver is not ready`() = runTest {
        val rig = JobRig(this)
        rig.driver.ready = false

        val result = rig.loop.claimOnce()

        assertEquals(JobLoop.ClaimResult.NOT_READY, result)
        assertTrue(rig.gateway.calls.isEmpty())
    }

    @Test
    fun `no claim while jobs are paused on the phone or the profile grants no job type`() = runTest {
        val paused = JobRig(this)
        paused.settings.setJobsPaused(true)
        assertEquals(JobLoop.ClaimResult.NOT_READY, paused.loop.claimOnce())

        val smsOnly = JobRig(this)
        smsOnly.settings.save(TestProfiles.smsOnly())
        assertEquals(JobLoop.ClaimResult.NOT_READY, smsOnly.loop.claimOnce())

        val noTypes = JobRig(this)
        noTypes.settings.save(TestProfiles.full().copy(ussd = TestProfiles.ussd.copy(canExecutePayout = false, canExecuteNameCheck = false)))
        assertEquals(JobLoop.ClaimResult.NOT_READY, noTypes.loop.claimOnce())

        assertTrue(paused.gateway.calls.isEmpty() && smsOnly.gateway.calls.isEmpty() && noTypes.gateway.calls.isEmpty())
    }

    @Test
    fun `a claimed job that does not start at step 1 is given up, never continued`() = runTest {
        val rig = JobRig(this)
        rig.gateway.claimHandler = { ApiResult.Success(JobResponse(TestJobs.evcPayout(nextStepNumber = 5))) }

        rig.loop.claimOnce()

        assertEquals(emptyList<String>(), rig.driver.calls)
        assertEquals(AbortReason.OTHER, rig.gateway.abortRequests.single().reasonCode)
    }

    @Test
    fun `without a job the phone claims again after claimPollSeconds`() = runTest {
        val rig = JobRig(this)

        backgroundScope.launch { rig.loop.run() }
        runCurrent()
        assertEquals(1, rig.gateway.calls.count { it == "claim" })
        advanceTimeBy(4_999)
        assertEquals(1, rig.gateway.calls.count { it == "claim" })
        advanceTimeBy(2)

        assertEquals(2, rig.gateway.calls.count { it == "claim" }, "claimPollSeconds = 5 in the profile")
    }

    @Test
    fun `an unreachable gateway backs the claims off to 60 s`() = runTest {
        val rig = JobRig(this)
        val claimTimes = mutableListOf<Long>()
        rig.gateway.claimHandler = {
            claimTimes.add(testScheduler.currentTime)
            ApiResult.NetworkError("UnknownHostException")
        }

        backgroundScope.launch { rig.loop.run() }
        advanceTimeBy(400_000)

        val waits = claimTimes.zipWithNext { first, second -> (second - first) / 1000 }
        assertEquals(listOf<Long>(5, 10, 20, 40, 60, 60), waits.take(6))
    }
}
