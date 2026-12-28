package com.kaamilpay.ussd.agent.data

import androidx.room.Dao
import androidx.room.Insert
import androidx.room.Query
import kotlinx.coroutines.flow.Flow

/** Queries of the activity history; only the newest rows are kept. */
@Dao
interface EventLogDao {

    @Insert
    suspend fun insert(row: EventLogEntity): Long

    @Query("DELETE FROM event_log WHERE id NOT IN (SELECT id FROM event_log ORDER BY id DESC LIMIT :keep)")
    suspend fun keepNewest(keep: Int): Int

    @Query("SELECT * FROM event_log ORDER BY id DESC LIMIT :limit")
    fun observeNewest(limit: Int): Flow<List<EventLogEntity>>

    @Query("SELECT * FROM event_log ORDER BY id")
    suspend fun all(): List<EventLogEntity>
}
