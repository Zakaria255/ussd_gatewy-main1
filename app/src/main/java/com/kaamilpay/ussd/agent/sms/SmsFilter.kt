package com.kaamilpay.ussd.agent.sms

import com.kaamilpay.ussd.agent.api.DeviceProfile

/**
 * Which SMS the phone keeps (S-13.5, Pu7-D-6): only senders in the cached profile's `payinListeners[].senderIds`.
 * The sender is trimmed, then compared exactly (case matters). Without a cached profile nothing is kept.
 */
class SmsFilter(private val profile: () -> DeviceProfile?) {

    /** The sender id to store, or null when this SMS is not for the gateway. */
    fun listenedSenderId(rawSender: String?): String? {
        val currentProfile = profile() ?: return null
        val sender = rawSender?.trim().orEmpty()
        if (sender.isEmpty()) {
            return null
        }
        val isListened = currentProfile.payinListeners.any { listener -> sender in listener.senderIds }
        if (!isListened) {
            return null
        }
        return sender
    }
}
