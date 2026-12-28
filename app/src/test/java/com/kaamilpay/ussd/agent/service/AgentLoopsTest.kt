package com.kaamilpay.ussd.agent.service

import com.kaamilpay.ussd.agent.api.ApiResult
import com.kaamilpay.ussd.agent.api.HeartbeatResponse
import com.kaamilpay.ussd.agent.support.ServiceRig
import com.kaamilpay.ussd.agent.support.TestProfiles
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

/** AC-15: the loops start only for the capabilities the profile grants, and start when a reload grants one. */
class AgentLoopsTest {

    @Test
    fun `an SMS-only phone forwards SMS and never asks for jobs`() = runTest {
        val rig = ServiceRig(this)
        rig.settings.save(TestProfiles.smsOnly())
        rig.outbox.store("192", "paid", 1_763_632_800_000L)

        rig.loops.start(backgroundScope)
        runCurrent()

        assertTrue("forward 1" in rig.gateway.calls)
        assertTrue("heartbeat" in rig.gateway.calls)
        assertFalse(rig.gateway.calls.any { it == "current" || it == "claim" })
    }

    @Test
    fun `a USSD-only phone claims jobs and never forwards SMS`() = runTest {
        val rig = ServiceRig(this)
        rig.settings.save(TestProfiles.ussdOnly())
        rig.outbox.store("192", "left from before", 1_763_632_800_000L)

        rig.loops.start(backgroundScope)
        runCurrent()

        assertTrue("current" in rig.gateway.calls && "claim" in rig.gateway.calls)
        assertFalse(rig.gateway.calls.any { it.startsWith("forward") })
    }

    @Test
    fun `a reloaded profile that grants SMS starts the SMS loop`() = runTest {
        val rig = ServiceRig(this)
        rig.settings.save(TestProfiles.ussdOnly())
        rig.outbox.store("192", "paid", 1_763_632_800_000L)
        rig.gateway.heartbeatHandler = { ApiResult.Success(HeartbeatResponse(9, "2026-11-20T10:00:00.000Z")) }
        rig.gateway.profileHandler = { ApiResult.Success(TestProfiles.full(profileVersion = 9)) }

        rig.loops.start(backgroundScope)
        runCurrent()

        assertTrue("forward 1" in rig.gateway.calls, rig.gateway.calls.toString())
    }

    @Test
    fun `without a cached profile the profile is loaded before anything else`() = runTest {
        val rig = ServiceRig(this)
        rig.settings.clear()
        var failuresLeft = 1
        rig.gateway.profileHandler = {
            if (failuresLeft > 0) {
                failuresLeft--
                ApiResult.NetworkError("ConnectException")
            } else {
                ApiResult.Success(TestProfiles.full())
            }
        }

        rig.loops.start(backgroundScope)
        runCurrent()
        assertEquals(listOf("profile"), rig.gateway.calls)
        advanceTimeBy(5_001)

        assertEquals(listOf("profile", "profile"), rig.gateway.calls.take(2))
        assertTrue("heartbeat" in rig.gateway.calls)
    }

    @Test
    fun `stop ends every loop`() = runTest {
        val rig = ServiceRig(this)
        rig.loops.start(backgroundScope)
        runCurrent()

        rig.loops.stop()
        val callsAtStop = rig.gateway.calls.size
        advanceTimeBy(600_000)

        assertFalse(rig.loops.isRunning)
        assertEquals(callsAtStop, rig.gateway.calls.size)
    }
}
