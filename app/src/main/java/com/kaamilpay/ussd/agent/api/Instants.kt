package com.kaamilpay.ussd.agent.api

import java.time.Instant
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter

/** Contract §1.4: instants are UTC ISO-8601 with milliseconds and `Z` (`2026-11-20T10:00:00.000Z`). */
object Instants {
    private val FORMAT: DateTimeFormatter =
        DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'").withZone(ZoneOffset.UTC)

    fun format(epochMillis: Long): String = FORMAT.format(Instant.ofEpochMilli(epochMillis))
}
