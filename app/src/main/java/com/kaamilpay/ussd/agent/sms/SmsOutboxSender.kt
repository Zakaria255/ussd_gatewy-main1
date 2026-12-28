package com.kaamilpay.ussd.agent.sms

import com.kaamilpay.ussd.agent.api.ApiResult
import com.kaamilpay.ussd.agent.api.DeviceGateway
import com.kaamilpay.ussd.agent.api.ForwardMessagesRequest
import com.kaamilpay.ussd.agent.api.ForwardMessagesResponse
import com.kaamilpay.ussd.agent.api.ForwardedMessage
import com.kaamilpay.ussd.agent.api.Instants
import com.kaamilpay.ussd.agent.config.Backoff
import com.kaamilpay.ussd.agent.config.DeviceSettingsStore
import com.kaamilpay.ussd.agent.config.LocalTimings
import com.kaamilpay.ussd.agent.data.EventKinds
import com.kaamilpay.ussd.agent.data.EventRecorder
import com.kaamilpay.ussd.agent.data.SmsOutboxEntity
import com.kaamilpay.ussd.agent.log.AgentLog
import kotlinx.coroutines.channels.ReceiveChannel
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.withTimeoutOrNull
import kotlin.time.Duration.Companion.seconds

/**
 * Forwards the outbox to the gateway (U-DEV.03, Pu7-D-7): up to `smsBatchSize` oldest rows per call, deletes the
 * acknowledged ones, keeps the rest and retries with back-off (5 s doubling to 5 min) while keeping the order. Runs
 * independently of the job loop (requirements §6).
 */
class SmsOutboxSender(
    private val outbox: SmsOutbox,
    private val gateway: DeviceGateway,
    private val settings: DeviceSettingsStore,
    private val recorder: EventRecorder,
    private val nudges: ReceiveChannel<Unit>,
) {
    enum class SendResult { SENT, IDLE, FAILED }

    private val backoff = Backoff(LocalTimings.smsRetryFirst, LocalTimings.smsRetryMax)

    suspend fun run() {
        while (currentCoroutineContext().isActive) {
            when (sendOnce()) {
                SendResult.SENT -> backoff.reset()
                SendResult.IDLE -> waitForWork()
                SendResult.FAILED -> delay(backoff.next())
            }
        }
    }

    /** One batch: SENT when every row of it was acknowledged, FAILED when some or all must be sent again. */
    suspend fun sendOnce(): SendResult {
        val profile = settings.current ?: return SendResult.IDLE
        if (settings.smsPaused.value) {
            return SendResult.IDLE
        }
        deleteExpiredRows()
        val batch = outbox.nextBatch(profile.settings.smsBatchSize.coerceAtLeast(1))
        if (batch.isEmpty()) {
            return SendResult.IDLE
        }
        val result = gateway.forwardMessages(ForwardMessagesRequest(batch.map { toMessage(it) }))
        return when (result) {
            is ApiResult.Success -> acknowledge(batch, result.data)
            is ApiResult.GatewayError -> failed("gateway answered ${result.code}")
            is ApiResult.NetworkError -> failed("no connection (${result.reason})")
        }
    }

    private suspend fun acknowledge(batch: List<SmsOutboxEntity>, answer: ForwardMessagesResponse): SendResult {
        val deleted = outbox.acknowledge(batch, answer.results)
        recorder.record(EventKinds.SMS, "Forwarded $deleted SMS to the gateway")
        AgentLog.info(TAG, "Forwarded ${batch.size} SMS, ${answer.results.size} answered, $deleted deleted")
        if (deleted < batch.size) {
            return SendResult.FAILED
        }
        return SendResult.SENT
    }

    private fun failed(reason: String): SendResult {
        AgentLog.warn(TAG, "SMS forward failed: $reason; the messages stay in the outbox")
        return SendResult.FAILED
    }

    private suspend fun deleteExpiredRows() {
        val deleted = outbox.deleteOlderThan(LocalTimings.smsOutboxMaxAge)
        if (deleted > 0) {
            AgentLog.warn(TAG, "Deleted $deleted SMS older than ${LocalTimings.smsOutboxMaxAge} that were never sent")
        }
    }

    /** Waits for the receiver's nudge, or one heartbeat interval as a safety net. */
    private suspend fun waitForWork() {
        backoff.reset()
        val heartbeatSeconds = settings.current?.settings?.heartbeatSeconds ?: return waitWithoutProfile()
        withTimeoutOrNull(heartbeatSeconds.seconds) { nudges.receive() }
    }

    private suspend fun waitWithoutProfile() {
        withTimeoutOrNull(LocalTimings.gatewayRetryMax) { nudges.receive() }
    }

    private fun toMessage(row: SmsOutboxEntity) = ForwardedMessage(
        senderId = row.senderId,
        messageText = row.messageText,
        receivedAt = Instants.format(row.receivedAtMillis),
    )

    private companion object {
        const val TAG = "SmsSender"
    }
}
