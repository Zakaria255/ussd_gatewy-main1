package com.kaamilpay.ussd.agent.data

import androidx.room.ColumnInfo
import androidx.room.Entity
import androidx.room.PrimaryKey

/**
 * One provider SMS waiting to be forwarded (Pu7-D-6, S-13.5). Written by the SMS receiver before anything else
 * happens, deleted only after the gateway acknowledged it (U-DEV.03). `id` order is arrival order.
 */
@Entity(tableName = "sms_outbox")
data class SmsOutboxEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    @ColumnInfo(name = "sender_id") val senderId: String,
    @ColumnInfo(name = "message_text") val messageText: String,
    @ColumnInfo(name = "received_at_millis") val receivedAtMillis: Long,
    @ColumnInfo(name = "state") val state: String = STATE_PENDING,
) {
    override fun toString(): String = "SmsOutboxEntity(id=$id, senderId=$senderId, receivedAtMillis=$receivedAtMillis)"

    companion object {
        const val STATE_PENDING = "PENDING"
    }
}
