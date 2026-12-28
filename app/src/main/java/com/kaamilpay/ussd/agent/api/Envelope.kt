package com.kaamilpay.ussd.agent.api

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonElement

/** The gateway envelope of every JSON answer (contract §2): `{traceId, status{code, message, fieldErrors?}, data}`. */
@Serializable
data class Envelope<T>(
    val traceId: String? = null,
    val status: EnvelopeStatus,
    val data: T? = null,
)

/** `status.code` is `"OK"` or a `KPU-nnnn` code (contract §3). */
@Serializable
data class EnvelopeStatus(
    val code: String,
    val message: String? = null,
    val fieldErrors: JsonElement? = null,
)
