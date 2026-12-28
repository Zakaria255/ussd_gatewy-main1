package com.kaamilpay.ussd.agent.data

import androidx.room.ColumnInfo
import androidx.room.Entity
import androidx.room.PrimaryKey

/**
 * One line of the activity screen (Pu7-D-14): when, what kind, a short result. A read-only history: nothing is ever
 * replayed from it (Pu7-D-10). The summary holds codes, references and masked numbers only: no PIN, no SMS text, no
 * customer name.
 */
@Entity(tableName = "event_log")
data class EventLogEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    @ColumnInfo(name = "occurred_at_millis") val occurredAtMillis: Long,
    @ColumnInfo(name = "kind") val kind: String,
    @ColumnInfo(name = "summary") val summary: String,
)

/** The kinds of [EventLogEntity]. */
object EventKinds {
    const val JOB = "JOB"
    const val SMS = "SMS"
    const val SESSION = "SESSION"
}
