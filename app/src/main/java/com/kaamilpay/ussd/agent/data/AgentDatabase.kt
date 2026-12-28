package com.kaamilpay.ussd.agent.data

import android.content.Context
import androidx.room.Database
import androidx.room.Room
import androidx.room.RoomDatabase

/**
 * The agent's own database: the SMS outbox and the activity history. There is no job table to replay (Pu7-D-10):
 * the job in hand lives only in memory.
 */
@Database(entities = [SmsOutboxEntity::class, EventLogEntity::class], version = 1, exportSchema = true)
abstract class AgentDatabase : RoomDatabase() {

    abstract fun smsOutboxDao(): SmsOutboxDao

    abstract fun eventLogDao(): EventLogDao

    companion object {
        private const val FILE_NAME = "kaamilpay-agent.db"

        fun open(context: Context): AgentDatabase =
            Room.databaseBuilder(context, AgentDatabase::class.java, FILE_NAME).build()
    }
}
