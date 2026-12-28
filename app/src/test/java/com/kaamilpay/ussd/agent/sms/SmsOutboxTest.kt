package com.kaamilpay.ussd.agent.sms

import com.kaamilpay.ussd.agent.api.ApiResult
import com.kaamilpay.ussd.agent.api.ForwardMessagesResponse
import com.kaamilpay.ussd.agent.api.GatewayClientFactory
import com.kaamilpay.ussd.agent.api.MessageResult
import com.kaamilpay.ussd.agent.config.Clock
import com.kaamilpay.ussd.agent.config.DeviceSettingsStore
import com.kaamilpay.ussd.agent.data.AgentDatabase
import com.kaamilpay.ussd.agent.data.EventRecorder
import com.kaamilpay.ussd.agent.support.FakeDeviceGateway
import com.kaamilpay.ussd.agent.support.InMemoryKeyValueStore
import com.kaamilpay.ussd.agent.support.TestDatabases
import com.kaamilpay.ussd.agent.support.TestProfiles
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.time.Duration.Companion.days

/**
 * AC-6 with the real Room table (in memory, and a file for the restart case): stored before any network call,
 * deleted only when acknowledged (also `isDuplicate`), kept on failure, sent in order, still there after a restart.
 */
@RunWith(RobolectricTestRunner::class)
class SmsOutboxTest {

    private val now = 1_763_632_800_000L
    private val clock = Clock { now }
    private val gateway = FakeDeviceGateway()
    private val settings = DeviceSettingsStore(InMemoryKeyValueStore(), GatewayClientFactory.json)
    private val noEvents = EventRecorder { _, _ -> }
    private lateinit var database: AgentDatabase
    private lateinit var outbox: SmsOutbox

    @Before
    fun open() {
        settings.save(TestProfiles.full())
        database = TestDatabases.inMemory()
        outbox = SmsOutbox(database.smsOutboxDao(), clock)
    }

    @After
    fun close() {
        database.close()
    }

    @Test
    fun receivedSmsIsInTheTableBeforeAnyNetworkCall() = runBlocking {
        var nudges = 0
        val intake = SmsIntake(SmsFilter { settings.current }, outbox, noEvents) { nudges++ }

        val stored = intake.receive("192", "Waxaad $5 ka heshay", now)

        assertTrue(stored)
        assertEquals(1, outbox.pendingCount())
        assertTrue("the receiver never calls the network", gateway.calls.isEmpty())
        assertEquals(1, nudges)
    }

    @Test
    fun smsOfAnotherSenderIsNotStored() = runBlocking {
        val intake = SmsIntake(SmsFilter { settings.current }, outbox, noEvents) {}

        val stored = intake.receive("+252615000099", "personal message", now)

        assertFalse(stored)
        assertEquals(0, outbox.pendingCount())
    }

    @Test
    fun successfulSendDeletesExactlyTheAcknowledgedRows() = runBlocking {
        store("first", "second", "third")
        gateway.forwardHandler = {
            ApiResult.Success(ForwardMessagesResponse(listOf(MessageResult(0, 11, false), MessageResult(2, 13, false))))
        }

        sender().sendOnce()

        val left = outbox.nextBatch(10)
        assertEquals(listOf("second"), left.map { it.messageText })
    }

    @Test
    fun duplicateAcknowledgementAlsoDeletes() = runBlocking {
        store("same text", "same text")
        gateway.forwardHandler = {
            ApiResult.Success(ForwardMessagesResponse(listOf(MessageResult(0, 11, false), MessageResult(1, 11, true))))
        }

        val result = sender().sendOnce()

        assertEquals(SmsOutboxSender.SendResult.SENT, result)
        assertEquals(0, outbox.pendingCount())
    }

    @Test
    fun failedSendKeepsTheRows() = runBlocking {
        store("first", "second")
        gateway.forwardHandler = { ApiResult.NetworkError("UnknownHostException") }

        val result = sender().sendOnce()

        assertEquals(SmsOutboxSender.SendResult.FAILED, result)
        assertEquals(2, outbox.pendingCount())
    }

    @Test
    fun rowsAreSentOldestFirstInBatchesOfTheProfileSize() = runBlocking {
        settings.save(TestProfiles.full(smsBatchSize = 2))
        store("m1", "m2", "m3", "m4", "m5")
        val sender = sender()

        repeat(3) { sender.sendOnce() }

        val sent = gateway.forwardRequests.map { request -> request.messages.map { it.messageText } }
        assertEquals(listOf(listOf("m1", "m2"), listOf("m3", "m4"), listOf("m5")), sent)
        assertEquals(0, outbox.pendingCount())
    }

    @Test
    fun rowsSurviveAProcessRestartAndAreSentAfterIt() = runBlocking {
        val before = TestDatabases.file("restart-test.db")
        SmsOutbox(before.smsOutboxDao(), clock).store("192", "paid 5", now)
        SmsOutbox(before.smsOutboxDao(), clock).store("192", "paid 7", now + 1)
        before.close()

        val after = TestDatabases.file("restart-test.db")
        val restartedOutbox = SmsOutbox(after.smsOutboxDao(), clock)
        val result = SmsOutboxSender(restartedOutbox, gateway, settings, noEvents, Channel()).sendOnce()

        assertEquals(SmsOutboxSender.SendResult.SENT, result)
        assertEquals(listOf("paid 5", "paid 7"), gateway.forwardRequests.single().messages.map { it.messageText })
        assertEquals(0, restartedOutbox.pendingCount())
        after.close()
    }

    @Test
    fun theReceiveTimeIsSentAsUtcWithMilliseconds() = runBlocking {
        outbox.store("192", "paid", 1_763_632_800_000L)

        sender().sendOnce()

        assertEquals("2025-11-20T10:00:00.000Z", gateway.forwardRequests.single().messages.single().receivedAt)
    }

    @Test
    fun rowsOlderThanSevenDaysAreDeleted() = runBlocking {
        outbox.store("192", "too old", now - 8.days.inWholeMilliseconds)
        outbox.store("192", "recent", now - 1.days.inWholeMilliseconds)

        sender().sendOnce()

        assertEquals(listOf("recent"), gateway.forwardRequests.single().messages.map { it.messageText })
    }

    @Test
    fun anotherUsersSignInDeletesTheOutbox() = runBlocking {
        store("left by the previous user")

        outbox.deleteAll()

        assertEquals(0, outbox.pendingCount())
    }

    private fun store(vararg texts: String) {
        texts.forEachIndexed { index, text -> outbox.store("192", text, now + index) }
    }

    private fun sender() = SmsOutboxSender(outbox, gateway, settings, noEvents, Channel())
}
