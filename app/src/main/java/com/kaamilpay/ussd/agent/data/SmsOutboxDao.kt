package com.kaamilpay.ussd.agent.data

import androidx.room.Dao
import androidx.room.Insert
import androidx.room.Query
import kotlinx.coroutines.flow.Flow

/** Queries of the SMS outbox (Pu7-D-6, Pu7-D-7). */
@Dao
interface SmsOutboxDao {

    /** Blocking on purpose: the SMS receiver writes the row before it lets the broadcast go (S-13.5). */
    @Insert
    fun insert(row: SmsOutboxEntity): Long

    @Query("SELECT * FROM sms_outbox WHERE state = 'PENDING' ORDER BY id LIMIT :limit")
    suspend fun oldestPending(limit: Int): List<SmsOutboxEntity>

    @Query("DELETE FROM sms_outbox WHERE id IN (:ids)")
    suspend fun deleteByIds(ids: List<Long>): Int

    @Query("DELETE FROM sms_outbox WHERE received_at_millis < :cutoffMillis")
    suspend fun deleteReceivedBefore(cutoffMillis: Long): Int

    @Query("DELETE FROM sms_outbox")
    fun deleteAll(): Int

    @Query("SELECT COUNT(*) FROM sms_outbox WHERE state = 'PENDING'")
    suspend fun pendingCount(): Int

    @Query("SELECT COUNT(*) FROM sms_outbox WHERE state = 'PENDING'")
    fun observePendingCount(): Flow<Int>
}
