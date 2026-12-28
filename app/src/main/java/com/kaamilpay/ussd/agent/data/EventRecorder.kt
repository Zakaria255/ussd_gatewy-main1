package com.kaamilpay.ussd.agent.data

import com.kaamilpay.ussd.agent.config.Clock
import com.kaamilpay.ussd.agent.config.ContractLimits

/** Writes activity lines; the job, SMS and service logic only knows this interface. */
fun interface EventRecorder {
    suspend fun record(kind: String, summary: String)
}

/** [EventRecorder] into Room, keeping the newest [ContractLimits.ACTIVITY_EVENTS_KEPT] lines. */
class RoomEventRecorder(private val dao: EventLogDao, private val clock: Clock) : EventRecorder {

    override suspend fun record(kind: String, summary: String) {
        dao.insert(EventLogEntity(occurredAtMillis = clock.nowMillis(), kind = kind, summary = summary))
        dao.keepNewest(ContractLimits.ACTIVITY_EVENTS_KEPT)
    }
}
