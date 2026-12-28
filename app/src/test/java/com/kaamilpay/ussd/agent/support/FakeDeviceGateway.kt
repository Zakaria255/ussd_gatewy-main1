package com.kaamilpay.ussd.agent.support

import com.kaamilpay.ussd.agent.api.AbortRequest
import com.kaamilpay.ussd.agent.api.AbortResponse
import com.kaamilpay.ussd.agent.api.ApiResult
import com.kaamilpay.ussd.agent.api.DeviceGateway
import com.kaamilpay.ussd.agent.api.DeviceProfile
import com.kaamilpay.ussd.agent.api.ForwardMessagesRequest
import com.kaamilpay.ussd.agent.api.ForwardMessagesResponse
import com.kaamilpay.ussd.agent.api.HeartbeatRequest
import com.kaamilpay.ussd.agent.api.HeartbeatResponse
import com.kaamilpay.ussd.agent.api.JobResponse
import com.kaamilpay.ussd.agent.api.MessageResult
import com.kaamilpay.ussd.agent.api.StepResultRequest
import com.kaamilpay.ussd.agent.api.StepVerdict
import java.util.Collections

/**
 * A scripted gateway: every endpoint answers through a replaceable handler, and every call is written to [calls]
 * in order (`"claim"`, `"report 1/3 SCREEN"`, `"abort 1 APP_RESTARTED"`, …) so a test can assert the sequence.
 */
class FakeDeviceGateway : DeviceGateway {

    val calls: MutableList<String> = Collections.synchronizedList(mutableListOf())
    val forwardRequests: MutableList<ForwardMessagesRequest> = Collections.synchronizedList(mutableListOf())
    val heartbeatRequests: MutableList<HeartbeatRequest> = Collections.synchronizedList(mutableListOf())
    val stepRequests: MutableList<Pair<Int, StepResultRequest>> = Collections.synchronizedList(mutableListOf())
    val abortRequests: MutableList<AbortRequest> = Collections.synchronizedList(mutableListOf())

    var profileHandler: suspend () -> ApiResult<DeviceProfile> = { ApiResult.Success(TestProfiles.full()) }
    var heartbeatHandler: suspend (HeartbeatRequest) -> ApiResult<HeartbeatResponse> = {
        ApiResult.Success(HeartbeatResponse(TestProfiles.full().profileVersion, "2026-11-20T10:00:00.000Z"))
    }
    var forwardHandler: suspend (ForwardMessagesRequest) -> ApiResult<ForwardMessagesResponse> = { request ->
        ApiResult.Success(acknowledgeAll(request))
    }
    var claimHandler: suspend () -> ApiResult<JobResponse> = { ApiResult.Success(JobResponse(null)) }
    var currentHandler: suspend () -> ApiResult<JobResponse> = { ApiResult.Success(JobResponse(null)) }
    var reportHandler: suspend (Int, StepResultRequest) -> ApiResult<StepVerdict> = { step, _ ->
        ApiResult.Success(StepVerdict(step, "PROMPT", "CONTINUE", step + 1, "RUNNING"))
    }
    var abortHandler: suspend (AbortRequest) -> ApiResult<AbortResponse> = {
        ApiResult.Success(AbortResponse("QUEUED"))
    }

    override suspend fun profile(): ApiResult<DeviceProfile> {
        calls.add("profile")
        return profileHandler()
    }

    override suspend fun heartbeat(request: HeartbeatRequest): ApiResult<HeartbeatResponse> {
        calls.add("heartbeat")
        heartbeatRequests.add(request)
        return heartbeatHandler(request)
    }

    override suspend fun forwardMessages(request: ForwardMessagesRequest): ApiResult<ForwardMessagesResponse> {
        calls.add("forward ${request.messages.size}")
        forwardRequests.add(request)
        return forwardHandler(request)
    }

    override suspend fun claimJob(): ApiResult<JobResponse> {
        calls.add("claim")
        return claimHandler()
    }

    override suspend fun reportStep(transactionId: Long, stepNumber: Int, request: StepResultRequest): ApiResult<StepVerdict> {
        calls.add("report $transactionId/$stepNumber ${request.outcome}")
        stepRequests.add(stepNumber to request)
        return reportHandler(stepNumber, request)
    }

    override suspend fun currentJob(): ApiResult<JobResponse> {
        calls.add("current")
        return currentHandler()
    }

    override suspend fun abortJob(transactionId: Long, request: AbortRequest): ApiResult<AbortResponse> {
        calls.add("abort $transactionId ${request.reasonCode}")
        abortRequests.add(request)
        return abortHandler(request)
    }

    companion object {
        fun acknowledgeAll(request: ForwardMessagesRequest) = ForwardMessagesResponse(
            request.messages.indices.map { MessageResult(it, 1000L + it, false) },
        )
    }
}
