package com.kaamilpay.ussd.agent.sms

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony
import android.telephony.SmsMessage
import com.kaamilpay.ussd.agent.AgentApplication
import com.kaamilpay.ussd.agent.log.AgentLog
import kotlinx.coroutines.launch

/**
 * `SMS_RECEIVED` (Pu7-D-6): joins the parts of a multi-part SMS, hands each message to [SmsIntake] (sender filter and
 * the outbox write) and keeps the broadcast alive (`goAsync`) until the rows are written. No network call here.
 * The receive time is the SMS's own timestamp, so the same SMS delivered twice by the system has the same time and
 * the gateway answers the second as a duplicate (requirements §6).
 */
class SmsReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) {
            return
        }
        val parts = Telephony.Sms.Intents.getMessagesFromIntent(intent)
        if (parts.isNullOrEmpty()) {
            return
        }
        val messages = joinParts(parts.filterNotNull())
        val graph = (context.applicationContext as AgentApplication).graph
        val pending = goAsync()
        graph.backgroundScope.launch {
            try {
                for (message in messages) {
                    graph.smsIntake.receive(message.sender, message.text, message.receivedAtMillis)
                }
            } catch (exception: RuntimeException) {
                AgentLog.error(TAG, "Could not store a received SMS: ${exception.javaClass.simpleName}")
            } finally {
                pending.finish()
            }
        }
    }

    private data class ReceivedSms(val sender: String?, val text: String, val receivedAtMillis: Long)

    /** Parts of one SMS arrive in order in one broadcast; consecutive parts of one sender are one message. */
    private fun joinParts(parts: List<SmsMessage>): List<ReceivedSms> {
        val messages = mutableListOf<ReceivedSms>()
        for (part in parts) {
            val sender = part.originatingAddress
            val body = part.messageBody.orEmpty()
            val previous = messages.lastOrNull()
            if (previous != null && previous.sender == sender) {
                messages[messages.lastIndex] = previous.copy(text = previous.text + body)
            } else {
                messages.add(ReceivedSms(sender, body, part.timestampMillis))
            }
        }
        return messages
    }

    private companion object {
        const val TAG = "SmsReceiver"
    }
}
