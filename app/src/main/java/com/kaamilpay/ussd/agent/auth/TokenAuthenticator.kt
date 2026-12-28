package com.kaamilpay.ussd.agent.auth

import com.kaamilpay.ussd.agent.api.GatewayErrorCodes
import com.kaamilpay.ussd.agent.api.readEnvelopeStatus
import kotlinx.serialization.json.Json
import okhttp3.Authenticator
import okhttp3.Request
import okhttp3.Response
import okhttp3.Route

/**
 * OkHttp's answer to a 401 (Pu7-D-4, AC-4): `KPU-1003` → one refresh through [SessionManager.refreshAfter] (single
 * flight) and one retry with the new token; any other 401 ends the session. Never for U-AUTH.01/02 themselves, and
 * never twice for one call.
 */
class TokenAuthenticator(
    private val json: Json,
    private val sessionManager: () -> SessionManager,
) : Authenticator {

    override fun authenticate(route: Route?, response: Response): Request? {
        if (AuthPaths.isPublic(response.request.url)) {
            return null
        }
        if (response.priorResponse != null) {
            return null
        }
        val code = readEnvelopeStatus(json, response.peekBody(MAX_ERROR_BODY_BYTES).string())?.code
        if (code != GatewayErrorCodes.ACCESS_TOKEN_EXPIRED) {
            sessionManager().endSession(SessionManager.signOutReasonFor(code) ?: SignOutReason.SESSION_ENDED)
            return null
        }
        val failedToken = response.request.header(DeviceIdInterceptor.AUTHORIZATION_HEADER)
            ?.removePrefix(DeviceIdInterceptor.BEARER_PREFIX)
        val newToken = sessionManager().refreshAfter(failedToken) ?: return null
        return response.request.newBuilder()
            .header(DeviceIdInterceptor.AUTHORIZATION_HEADER, DeviceIdInterceptor.BEARER_PREFIX + newToken)
            .build()
    }

    private companion object {
        const val MAX_ERROR_BODY_BYTES = 16_384L
    }
}
