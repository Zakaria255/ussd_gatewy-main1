package com.kaamilpay.ussd.agent.sms

import com.kaamilpay.ussd.agent.api.MessageResult
import com.kaamilpay.ussd.agent.config.Clock
import com.kaamilpay.ussd.agent.data.SmsOutboxDao
import com.kaamilpay.ussd.agent.data.SmsOutboxEntity
import kotlinx.coroutines.flow.Flow
import kotlin.time.Duration

/**
 * The durable SMS outbox (S-13.5, Pu7-D-6, Pu7-D-7) over the Room table `sms_outbox`: a row is written before any
 * network call and deleted only for a message the gateway acknowledged (U-DEV.03 `results[].index`).
 */
class SmsOutbox(private val dao: SmsOutboxDao, private val clock: Clock) {

    /** Blocking: the receiver calls it before it lets the broadcast go. Returns the row id. */
    fun store(senderId: String, messageText: String, receivedAtMillis: Long): Long =
        dao.insert(SmsOutboxEntity(senderId = senderId, messageText = messageText, receivedAtMillis = receivedAtMillis))

    /** The oldest waiting rows, in arrival order. */
    suspend fun nextBatch(limit: Int): List<SmsOutboxEntity> = dao.oldestPending(limit)

    /**
     * Deletes the rows of [batch] whose position appears in the gateway's [results] (new or `isDuplicate`, both are
     * stored on the gateway). Returns how many rows were deleted; the others stay for the next attempt.
     */
    suspend fun acknowledge(batch: List<SmsOutboxEntity>, results: List<MessageResult>): Int {
        val acknowledgedIds = results
            .map { it.index }
            .filter { it in batch.indices }
            .map { batch[it].id }
            .distinct()
        if (acknowledgedIds.isEmpty()) {
            return 0
        }
        return dao.deleteByIds(acknowledgedIds)
    }

    /** Deletes rows received longer than [maxAge] ago; returns how many. */
    suspend fun deleteOlderThan(maxAge: Duration): Int {
        val cutoff = clock.nowMillis() - maxAge.inWholeMilliseconds
        return dao.deleteReceivedBefore(cutoff)
    }

    suspend fun pendingCount(): Int = dao.pendingCount()

    fun observePendingCount(): Flow<Int> = dao.observePendingCount()

    /** Blocking; used when another device user signs in on this phone (requirements §6). */
    fun deleteAll(): Int = dao.deleteAll()
}
