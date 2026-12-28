package com.kaamilpay.ussd.agent.api

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import retrofit2.Call
import retrofit2.Response
import java.io.IOException

/** The answer of one gateway call as the agent sees it: data, a gateway error, or no answer at all. */
sealed interface ApiResult<out T> {

    data class Success<T>(val data: T) : ApiResult<T>

    /** The gateway answered with an error envelope (or a non-JSON error page). */
    data class GatewayError(val httpStatus: Int, val code: String, val message: String?) : ApiResult<Nothing> {
        /** Worth asking again later: the gateway is busy or broken, not refusing this request. */
        val isRetryable: Boolean
            get() = httpStatus >= 500 || httpStatus == 429
    }

    /** No answer: no network, timeout, connection refused. */
    data class NetworkError(val reason: String) : ApiResult<Nothing>
}

/** True when the call should simply be tried again after a wait. */
val ApiResult<*>.isRetryable: Boolean
    get() = when (this) {
        is ApiResult.Success -> false
        is ApiResult.NetworkError -> true
        is ApiResult.GatewayError -> isRetryable
    }

/** Turns one Retrofit call into an [ApiResult]; a success without `data` counts as an error (contract §1.4). */
suspend fun <T : Any> callGateway(json: Json, call: suspend () -> Response<Envelope<T>>): ApiResult<T> {
    val response = try {
        call()
    } catch (exception: IOException) {
        return ApiResult.NetworkError(exception.javaClass.simpleName)
    }
    if (!response.isSuccessful) {
        return readError(json, response.code(), response.errorBody()?.string())
    }
    val data = response.body()?.data
    if (data == null) {
        return ApiResult.GatewayError(response.code(), NO_DATA_CODE, "The answer had no data")
    }
    return ApiResult.Success(data)
}

/** Like [callGateway] for an endpoint whose `data` is `null` (U-AUTH.03). */
suspend fun callGatewayWithoutData(json: Json, call: suspend () -> Response<Envelope<JsonElement>>): ApiResult<Unit> {
    val response = try {
        call()
    } catch (exception: IOException) {
        return ApiResult.NetworkError(exception.javaClass.simpleName)
    }
    if (!response.isSuccessful) {
        return readError(json, response.code(), response.errorBody()?.string())
    }
    return ApiResult.Success(Unit)
}

/** The blocking form of [callGateway], for the one call made inside the OkHttp authenticator (U-AUTH.02). */
fun <T : Any> executeGateway(json: Json, call: () -> Call<Envelope<T>>): ApiResult<T> {
    val response = try {
        call().execute()
    } catch (exception: IOException) {
        return ApiResult.NetworkError(exception.javaClass.simpleName)
    }
    if (!response.isSuccessful) {
        return readError(json, response.code(), response.errorBody()?.string())
    }
    val data = response.body()?.data
    if (data == null) {
        return ApiResult.GatewayError(response.code(), NO_DATA_CODE, "The answer had no data")
    }
    return ApiResult.Success(data)
}

/** Reads the `status` of an error envelope; a body that is not an envelope keeps the HTTP status only. */
fun readError(json: Json, httpStatus: Int, body: String?): ApiResult.GatewayError {
    val status = readEnvelopeStatus(json, body)
    if (status == null) {
        return ApiResult.GatewayError(httpStatus, "HTTP-$httpStatus", null)
    }
    return ApiResult.GatewayError(httpStatus, status.code, status.message)
}

fun readEnvelopeStatus(json: Json, body: String?): EnvelopeStatus? {
    if (body.isNullOrBlank()) {
        return null
    }
    return try {
        json.decodeFromString<Envelope<JsonElement>>(body).status
    } catch (exception: IllegalArgumentException) {
        null
    }
}

private const val NO_DATA_CODE = "NO-DATA"
