package com.kaamilpay.ussd.agent.service

import com.kaamilpay.ussd.agent.api.ApiResult
import com.kaamilpay.ussd.agent.api.HeartbeatRequest
import com.kaamilpay.ussd.agent.api.HeartbeatResponse
import com.kaamilpay.ussd.agent.sms.SmsFilter
import com.kaamilpay.ussd.agent.support.ServiceRig
import com.kaamilpay.ussd.agent.support.TestProfiles
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

/** AC-15 (and the heartbeat half of AC-13): what the heartbeat says, profile reload on a new version, profile timings. */
class HeartbeatLoopTest {

    @Test
    fun `the heartbeat carries version, battery, readiness and the outbox count`() = runTest {
        val rig = ServiceRig(this)
        rig.outbox.store("192", "one", 1_763_632_800_000L)
        rig.outbox.store("192", "two", 1_763_632_800_001L)

        rig.heartbeat.beatOnce()

        assertEquals(HeartbeatRequest("1.0.0-test", 80, true, true, 2), rig.gateway.heartbeatRequests.single())
        assertTrue(rig.state.state.value.isOnline)
    }

    @Test
    fun `AC-13 a driver that is not ready is reported as isUssdReady false`() = runTest {
        val rig = ServiceRig(this)
        rig.jobs.driver.ready = false

        rig.heartbeat.beatOnce()

        assertFalse(rig.gateway.heartbeatRequests.single().isUssdReady)
    }

    @Test
    fun `a capability paused on the phone, or missing the permission, is reported as not ready`() = runTest {
        val rig = ServiceRig(this)
        rig.settings.setJobsPaused(true)
        rig.settings.setSmsPaused(true)
        rig.heartbeat.beatOnce()

        val noPermission = ServiceRig(this)
        noPermission.smsPermission = false
        noPermission.heartbeat.beatOnce()

        val paused = rig.gateway.heartbeatRequests.single()
        assertFalse(paused.isUssdReady)
        assertFalse(paused.isSmsReady)
        assertFalse(noPermission.gateway.heartbeatRequests.single().isSmsReady)
    }

    @Test
    fun `a changed profileVersion reloads the profile and the SMS sender list`() = runTest {
        val rig = ServiceRig(this)
        val newListener = TestProfiles.listener.copy(senderIds = listOf("SAHAL"))
        rig.gateway.heartbeatHandler = { ApiResult.Success(HeartbeatResponse(5, "2026-11-20T10:00:00.000Z")) }
        rig.gateway.profileHandler = { ApiResult.Success(TestProfiles.full(profileVersion = 5).copy(payinListeners = listOf(newListener))) }
        val filter = SmsFilter { rig.settings.current }
        assertNull(filter.listenedSenderId("SAHAL"))

        rig.heartbeat.beatOnce()

        assertEquals(listOf("heartbeat", "profile"), rig.gateway.calls)
        assertEquals(5, rig.settings.current!!.profileVersion)
        assertEquals("SAHAL", filter.listenedSenderId("SAHAL"))
        assertNull(filter.listenedSenderId("192"))
    }

    @Test
    fun `the same profileVersion does not reload`() = runTest {
        val rig = ServiceRig(this)

        rig.heartbeat.beatOnce()

        assertEquals(listOf("heartbeat"), rig.gateway.calls)
    }

    @Test
    fun `the interval is the profile's heartbeatSeconds, also after the profile changed it`() = runTest {
        val rig = ServiceRig(this)
        val times = mutableListOf<Long>()
        var version = 4L
        rig.gateway.heartbeatHandler = {
            times.add(testScheduler.currentTime)
            ApiResult.Success(HeartbeatResponse(version, "2026-11-20T10:00:00.000Z"))
        }
        rig.gateway.profileHandler = {
            ApiResult.Success(TestProfiles.full(profileVersion = 5).copy(settings = TestProfiles.settings.copy(heartbeatSeconds = 10)))
        }

        backgroundScope.launch { rig.heartbeat.run() }
        advanceTimeBy(60_001)
        version = 5
        advanceTimeBy(30_000)

        assertEquals(listOf(0L, 30_000L, 60_000L, 90_000L), times.take(4), "30 s from the first profile")
        advanceTimeBy(10_000)
        assertEquals(100_000L, times[4], "10 s from the reloaded profile")
    }

    @Test
    fun `an unreachable gateway marks the phone offline and backs off to 60 s`() = runTest {
        val rig = ServiceRig(this)
        val times = mutableListOf<Long>()
        rig.gateway.heartbeatHandler = {
            times.add(testScheduler.currentTime)
            ApiResult.NetworkError("UnknownHostException")
        }

        backgroundScope.launch { rig.heartbeat.run() }
        runCurrent()
        assertFalse(rig.state.state.value.isOnline)
        advanceTimeBy(300_000)

        val waits = times.zipWithNext { first, second -> (second - first) / 1000 }
        assertEquals(listOf<Long>(5, 10, 20, 40, 60, 60), waits.take(6))
    }
}
