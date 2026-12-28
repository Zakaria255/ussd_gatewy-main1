package com.kaamilpay.ussd.agent.support

import com.kaamilpay.ussd.agent.data.SmsOutboxDao
import com.kaamilpay.ussd.agent.data.SmsOutboxEntity
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow

/**
 * The outbox table as a list, for tests that run on virtual time (back-off) where Room's own threads would race the
 * test clock. The Room behaviour itself is tested in `SmsOutboxTest`.
 */
class InMemorySmsOutboxDao : SmsOutboxDao {
    val rows = mutableListOf<SmsOutboxEntity>()
    private var nextId = 1L
    private val count = MutableStateFlow(0)

    override fun insert(row: SmsOutboxEntity): Long = synchronized(rows) {
        val stored = row.copy(id = nextId)
        nextId++
        rows.add(stored)
        count.value = rows.size
        stored.id
    }

    override suspend fun oldestPending(limit: Int): List<SmsOutboxEntity> = synchronized(rows) {
        rows.sortedBy { it.id }.take(limit)
    }

    override suspend fun deleteByIds(ids: List<Long>): Int = removeWhere { it.id in ids }

    override suspend fun deleteReceivedBefore(cutoffMillis: Long): Int = removeWhere { it.receivedAtMillis < cutoffMillis }

    override fun deleteAll(): Int = removeWhere { true }

    override suspend fun pendingCount(): Int = synchronized(rows) { rows.size }

    override fun observePendingCount(): Flow<Int> = count

    private fun removeWhere(predicate: (SmsOutboxEntity) -> Boolean): Int = synchronized(rows) {
        val before = rows.size
        rows.removeAll(predicate)
        count.value = rows.size
        before - rows.size
    }
}
