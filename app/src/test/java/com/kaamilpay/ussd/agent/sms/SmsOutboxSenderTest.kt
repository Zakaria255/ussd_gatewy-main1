package com.kaamilpay.ussd.agent.sms

import com.kaamilpay.ussd.agent.api.ApiResult
import com.kaamilpay.ussd.agent.api.GatewayClientFactory
import com.kaamilpay.ussd.agent.config.Clock
import com.kaamilpay.ussd.agent.config.DeviceSettingsStore
import com.kaamilpay.ussd.agent.data.EventRecorder
import com.kaamilpay.ussd.agent.support.FakeDeviceGateway
import com.kaamilpay.ussd.agent.support.InMemoryKeyValueStore
import com.kaamilpay.ussd.agent.support.InMemorySmsOutboxDao
import com.kaamilpay.ussd.agent.support.TestProfiles
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

/** AC-6, the sender loop on virtual time: back-off 5 s doubling to 5 min, reset after success, nudged by the receiver. */
class SmsOutboxSenderTest {

    private val dao = InMemorySmsOutboxDao()
    private val outbox = SmsOutbox(dao, Clock { 1_763_632_800_000L })
    private val gateway = FakeDeviceGateway()
    private val settings = DeviceSettingsStore(InMemoryKeyValueStore(), GatewayClientFactory.json)
    private val nudges = Channel<Unit>(Channel.CONFLATED)
    private val sender = SmsOutboxSender(outbox, gateway, settings, EventRecorder { _, _ -> }, nudges)

    @Test
    fun `failed sends back off 5 s doubling up to 5 minutes`() = runTest {
        settings.save(TestProfiles.full())
        outbox.store("192", "paid", 1_763_632_800_000L)
        val callTimes = recordCallTimes { ApiResult.NetworkError("SocketTimeoutException") }

        backgroundScope.launch { sender.run() }
        advanceTimeBy(700_001)

        val waits = callTimes.zipWithNext { first, second -> (second - first) / 1000 }
        assertEquals(listOf<Long>(5, 10, 20, 40, 80, 160, 300), waits.take(7))
        assertEquals(1, dao.rows.size, "nothing is lost while the gateway is unreachable")
    }

    @Test
    fun `a success after failures sends the rest at once`() = runTest {
        settings.save(TestProfiles.full(smsBatchSize = 1))
        outbox.store("192", "first", 1_763_632_800_000L)
        outbox.store("192", "second", 1_763_632_800_001L)
        var failuresLeft = 2
        recordCallTimes { request ->
            if (failuresLeft > 0) {
                failuresLeft--
                ApiResult.NetworkError("ConnectException")
            } else {
                ApiResult.Success(FakeDeviceGateway.acknowledgeAll(request))
            }
        }

        backgroundScope.launch { sender.run() }
        advanceTimeBy(15_001)

        assertEquals(0, dao.rows.size)
        val sent = gateway.forwardRequests.map { it.messages.single().messageText }
        assertEquals(listOf("first", "first", "first", "second"), sent)
    }

    @Test
    fun `an idle sender wakes up when the receiver nudges it`() = runTest {
        settings.save(TestProfiles.full())
        backgroundScope.launch { sender.run() }
        runCurrent()
        assertEquals(0, gateway.forwardRequests.size)

        outbox.store("192", "paid", 1_763_632_800_000L)
        nudges.trySend(Unit)
        runCurrent()

        assertEquals(1, gateway.forwardRequests.size)
    }

    @Test
    fun `paused forwarding sends nothing and keeps the rows`() = runTest {
        settings.save(TestProfiles.full())
        settings.setSmsPaused(true)
        outbox.store("192", "paid", 1_763_632_800_000L)

        val result = sender.sendOnce()

        assertEquals(SmsOutboxSender.SendResult.IDLE, result)
        assertEquals(1, dao.rows.size)
    }

    private fun TestScope.recordCallTimes(
        answer: (com.kaamilpay.ussd.agent.api.ForwardMessagesRequest) -> ApiResult<com.kaamilpay.ussd.agent.api.ForwardMessagesResponse>,
    ): List<Long> {
        val times = mutableListOf<Long>()
        gateway.forwardHandler = { request ->
            times.add(testScheduler.currentTime)
            answer(request)
        }
        return times
    }
}
