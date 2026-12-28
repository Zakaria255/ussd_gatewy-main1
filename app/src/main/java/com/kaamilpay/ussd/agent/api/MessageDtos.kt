package com.kaamilpay.ussd.agent.api

import kotlinx.serialization.Serializable

/** U-DEV.03 request: 1 … `smsBatchSize` messages, oldest first. */
@Serializable
data class ForwardMessagesRequest(
    val messages: List<ForwardedMessage>,
)

/** One provider SMS, `messageText` exactly as received; `receivedAt` the phone's clock in UTC. */
@Serializable
data class ForwardedMessage(
    val senderId: String,
    val messageText: String,
    val receivedAt: String,
) {
    override fun toString(): String = "ForwardedMessage(senderId=$senderId, messageText=***, receivedAt=$receivedAt)"
}

/** U-DEV.03 response `{results: [{index, messageId, isDuplicate}]}`. */
@Serializable
data class ForwardMessagesResponse(
    val results: List<MessageResult>,
)

/** `index` is the 0-based position of the message in the request. */
@Serializable
data class MessageResult(
    val index: Int,
    val messageId: Long,
    val isDuplicate: Boolean,
)
