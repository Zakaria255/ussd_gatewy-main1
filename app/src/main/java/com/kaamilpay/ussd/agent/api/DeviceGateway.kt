package com.kaamilpay.ussd.agent.api

import kotlinx.serialization.json.Json

/**
 * The device endpoints (contract §7, U-DEV.01–07) as plain Kotlin: the job, SMS and service logic depends on this
 * interface only, so unit tests run it against a fake. [RetrofitDeviceGateway] is the real one.
 */
interface DeviceGateway {
    suspend fun profile(): ApiResult<DeviceProfile>
    suspend fun heartbeat(request: HeartbeatRequest): ApiResult<HeartbeatResponse>
    suspend fun forwardMessages(request: ForwardMessagesRequest): ApiResult<ForwardMessagesResponse>
    suspend fun claimJob(): ApiResult<JobResponse>
    suspend fun reportStep(transactionId: Long, stepNumber: Int, request: StepResultRequest): ApiResult<StepVerdict>
    suspend fun currentJob(): ApiResult<JobResponse>
    suspend fun abortJob(transactionId: Long, request: AbortRequest): ApiResult<AbortResponse>
}

/** [DeviceGateway] over the Retrofit [GatewayApi]. */
class RetrofitDeviceGateway(private val api: GatewayApi, private val json: Json) : DeviceGateway {

    override suspend fun profile() = callGateway(json) { api.profile() }

    override suspend fun heartbeat(request: HeartbeatRequest) = callGateway(json) { api.heartbeat(request) }

    override suspend fun forwardMessages(request: ForwardMessagesRequest) =
        callGateway(json) { api.forwardMessages(request) }

    override suspend fun claimJob() = callGateway(json) { api.claimJob() }

    override suspend fun reportStep(transactionId: Long, stepNumber: Int, request: StepResultRequest) =
        callGateway(json) { api.reportStep(transactionId, stepNumber, request) }

    override suspend fun currentJob() = callGateway(json) { api.currentJob() }

    override suspend fun abortJob(transactionId: Long, request: AbortRequest) =
        callGateway(json) { api.abortJob(transactionId, request) }
}
