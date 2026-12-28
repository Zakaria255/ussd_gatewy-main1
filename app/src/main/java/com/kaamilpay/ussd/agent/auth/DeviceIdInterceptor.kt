package com.kaamilpay.ussd.agent.auth

import okhttp3.Interceptor
import okhttp3.Response

/**
 * Adds `X-Device-Id` (the install id) to every call: sign-in, refresh, sign-out and every device call (contract §1.3,
 * u1 R-14). Adds the access token as `Authorization: Bearer` to every call except the two public auth calls.
 */
class DeviceIdInterceptor(
    private val installId: InstallId,
    private val tokenStore: TokenStore,
) : Interceptor {

    override fun intercept(chain: Interceptor.Chain): Response {
        val original = chain.request()
        val builder = original.newBuilder().header(DEVICE_ID_HEADER, installId.value)
        val accessToken = tokenStore.accessToken
        if (accessToken != null && !AuthPaths.isPublic(original.url)) {
            builder.header(AUTHORIZATION_HEADER, BEARER_PREFIX + accessToken)
        }
        return chain.proceed(builder.build())
    }

    companion object {
        const val DEVICE_ID_HEADER = "X-Device-Id"
        const val AUTHORIZATION_HEADER = "Authorization"
        const val BEARER_PREFIX = "Bearer "
    }
}
