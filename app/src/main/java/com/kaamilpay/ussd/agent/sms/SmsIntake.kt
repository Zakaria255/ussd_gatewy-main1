package com.kaamilpay.ussd.agent.sms

import com.kaamilpay.ussd.agent.config.ContractLimits
import com.kaamilpay.ussd.agent.data.EventKinds
import com.kaamilpay.ussd.agent.data.EventRecorder
import com.kaamilpay.ussd.agent.log.AgentLog

/**
 * What happens to one received SMS (Pu7-D-6): filter by sender, write it to the outbox, then nudge the sender loop.
 * No network call here. The text is kept exactly as received; only a text longer than the contract's limit (2000) is
 * cut, so one oversized SMS cannot block the outbox for ever.
 */
class SmsIntake(
    private val filter: SmsFilter,
    private val outbox: SmsOutbox,
    private val recorder: EventRecorder,
    private val nudgeSender: () -> Unit,
) {
    /** Returns true when the SMS was stored. Call it off the main thread; the insert blocks. */
    suspend fun receive(rawSender: String?, messageText: String, receivedAtMillis: Long): Boolean {
        val senderId = filter.listenedSenderId(rawSender) ?: return false
        val text = messageText.take(ContractLimits.MESSAGE_TEXT_MAX_CHARS)
        outbox.store(senderId, text, receivedAtMillis)
        AgentLog.info(TAG, "Stored an SMS from $senderId in the outbox")
        recorder.record(EventKinds.SMS, "Received from $senderId, waiting to be sent")
        nudgeSender()
        return true
    }

    private companion object {
        const val TAG = "SmsIntake"
    }
}
