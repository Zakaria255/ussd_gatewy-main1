package com.kaamilpay.ussd.agent.auth

import com.kaamilpay.ussd.agent.api.readEnvelopeStatus
import kotlinx.serialization.json.Json
import okhttp3.Interceptor
import okhttp3.Response

/**
 * Ends the session on a 403 `KPU-1008` (switched off) or `KPU-1015` (bound to another install) of any signed-in call
 * (Pu7-D-4). A 401 is the [TokenAuthenticator]'s business; a refused sign-in only shows its reason.
 */
class SessionGuardInterceptor(
    private val json: Json,
    private val sessionManager: () -> SessionManager,
) : Interceptor {

    override fun intercept(chain: Interceptor.Chain): Response {
        val response = chain.proceed(chain.request())
        if (response.code != FORBIDDEN || AuthPaths.isPublic(response.request.url)) {
            return response
        }
        val code = readEnvelopeStatus(json, response.peekBody(MAX_ERROR_BODY_BYTES).string())?.code
        sessionManager().endSessionFor(code)
        return response
    }

    private companion object {
        const val FORBIDDEN = 403
        const val MAX_ERROR_BODY_BYTES = 16_384L
    }
}
