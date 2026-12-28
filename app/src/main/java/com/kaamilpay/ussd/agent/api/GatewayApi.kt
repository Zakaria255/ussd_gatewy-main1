package com.kaamilpay.ussd.agent.api

import kotlinx.serialization.json.JsonElement
import retrofit2.Call
import retrofit2.Response
import retrofit2.http.Body
import retrofit2.http.GET
import retrofit2.http.Headers
import retrofit2.http.POST
import retrofit2.http.Path

/**
 * The gateway endpoints a cashier phone calls (contract §5 U-AUTH.01–04, §7 U-DEV.01–07). Paths are relative to the
 * base URL `…/api/ussd/v1/`. `X-Device-Id` and `Authorization` are added by interceptors, never per call.
 */
interface GatewayApi {

    companion object {
        /** The gateway answers 415 to a POST without it (contract §1.3), also when the POST has no body. */
        const val JSON_CONTENT_TYPE = "Content-Type: application/json"
    }

    /** U-AUTH.01 POST /auth/login */
    @POST("auth/login")
    suspend fun login(@Body request: LoginRequest): Response<Envelope<Session>>

    /**
     * U-AUTH.02 POST /auth/refresh. A blocking [Call]: it runs inside the OkHttp authenticator, which already holds a
     * dispatcher thread; a synchronous call cannot wait for a free one.
     */
    @POST("auth/refresh")
    fun refresh(@Body request: RefreshRequest): Call<Envelope<Session>>

    /** U-AUTH.03 POST /auth/logout */
    @POST("auth/logout")
    @Headers(JSON_CONTENT_TYPE)
    suspend fun logout(): Response<Envelope<JsonElement>>

    /** U-AUTH.04 GET /auth/me */
    @GET("auth/me")
    suspend fun me(): Response<Envelope<UserProfile>>

    /** U-DEV.01 GET /device/profile */
    @GET("device/profile")
    suspend fun profile(): Response<Envelope<DeviceProfile>>

    /** U-DEV.02 POST /device/heartbeat */
    @POST("device/heartbeat")
    suspend fun heartbeat(@Body request: HeartbeatRequest): Response<Envelope<HeartbeatResponse>>

    /** U-DEV.03 POST /device/messages */
    @POST("device/messages")
    suspend fun forwardMessages(@Body request: ForwardMessagesRequest): Response<Envelope<ForwardMessagesResponse>>

    /** U-DEV.04 POST /device/jobs/claim (no body) */
    @POST("device/jobs/claim")
    @Headers(JSON_CONTENT_TYPE)
    suspend fun claimJob(): Response<Envelope<JobResponse>>

    /** U-DEV.05 POST /device/jobs/{transactionId}/steps/{stepNumber}/result */
    @POST("device/jobs/{transactionId}/steps/{stepNumber}/result")
    suspend fun reportStep(
        @Path("transactionId") transactionId: Long,
        @Path("stepNumber") stepNumber: Int,
        @Body request: StepResultRequest,
    ): Response<Envelope<StepVerdict>>

    /** U-DEV.06 GET /device/jobs/current */
    @GET("device/jobs/current")
    suspend fun currentJob(): Response<Envelope<JobResponse>>

    /** U-DEV.07 POST /device/jobs/{transactionId}/abort */
    @POST("device/jobs/{transactionId}/abort")
    suspend fun abortJob(
        @Path("transactionId") transactionId: Long,
        @Body request: AbortRequest,
    ): Response<Envelope<AbortResponse>>
}
