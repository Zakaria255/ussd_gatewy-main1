package com.kaamilpay.ussd.agent.api

import com.kaamilpay.ussd.agent.auth.DeviceIdInterceptor
import com.kaamilpay.ussd.agent.auth.InstallId
import com.kaamilpay.ussd.agent.auth.SessionGuardInterceptor
import com.kaamilpay.ussd.agent.auth.SessionManager
import com.kaamilpay.ussd.agent.auth.TokenAuthenticator
import com.kaamilpay.ussd.agent.auth.TokenStore
import kotlinx.serialization.json.Json
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import retrofit2.Retrofit
import retrofit2.converter.kotlinx.serialization.asConverterFactory
import java.util.concurrent.TimeUnit

/**
 * Builds the one HTTP client of the agent: the JSON rules of the contract (§1.4: unknown fields ignored, nulls
 * written), `X-Device-Id` and Bearer on every call, the session guard and the token authenticator. No logging
 * interceptor: bodies hold tokens, PINs and SMS texts.
 */
object GatewayClientFactory {

    val json: Json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
        explicitNulls = true
    }

    fun createApi(
        baseUrl: String,
        installId: InstallId,
        tokenStore: TokenStore,
        sessionManager: () -> SessionManager,
        httpTimeoutSeconds: Long = DEFAULT_HTTP_TIMEOUT_SECONDS,
    ): GatewayApi {
        val client = OkHttpClient.Builder()
            .connectTimeout(httpTimeoutSeconds, TimeUnit.SECONDS)
            .readTimeout(httpTimeoutSeconds, TimeUnit.SECONDS)
            .writeTimeout(httpTimeoutSeconds, TimeUnit.SECONDS)
            .addInterceptor(DeviceIdInterceptor(installId, tokenStore))
            .addInterceptor(SessionGuardInterceptor(json, sessionManager))
            .authenticator(TokenAuthenticator(json, sessionManager))
            .build()
        return Retrofit.Builder()
            .baseUrl(baseUrl)
            .client(client)
            .addConverterFactory(json.asConverterFactory(JSON_MEDIA_TYPE.toMediaType()))
            .build()
            .create(GatewayApi::class.java)
    }

    private const val JSON_MEDIA_TYPE = "application/json"

    /** The gateway answers within seconds; a hung call must not hold a USSD step for long. */
    private const val DEFAULT_HTTP_TIMEOUT_SECONDS = 30L
}
