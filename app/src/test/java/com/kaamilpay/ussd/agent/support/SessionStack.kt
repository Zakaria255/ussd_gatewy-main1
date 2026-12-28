package com.kaamilpay.ussd.agent.support

import com.kaamilpay.ussd.agent.api.GatewayApi
import com.kaamilpay.ussd.agent.api.GatewayClientFactory
import com.kaamilpay.ussd.agent.api.RetrofitDeviceGateway
import com.kaamilpay.ussd.agent.auth.EncryptedTokenStore
import com.kaamilpay.ussd.agent.auth.InstallId
import com.kaamilpay.ussd.agent.auth.SessionManager
import okhttp3.mockwebserver.MockWebServer
import java.util.concurrent.atomic.AtomicInteger

/**
 * The real HTTP stack of the agent (interceptors, authenticator, session manager, token store) pointed at a
 * MockWebServer. Passing the same [store] again simulates an app restart.
 */
class SessionStack(server: MockWebServer, val store: InMemoryKeyValueStore = InMemoryKeyValueStore()) {
    val userChanges = AtomicInteger()
    val installId = InstallId(store)
    val tokenStore = EncryptedTokenStore(store, GatewayClientFactory.json)
    lateinit var sessionManager: SessionManager
    val api: GatewayApi = GatewayClientFactory.createApi(
        baseUrl = server.url("/api/ussd/v1/").toString(),
        installId = installId,
        tokenStore = tokenStore,
        sessionManager = { sessionManager },
    )
    val gateway = RetrofitDeviceGateway(api, GatewayClientFactory.json)

    init {
        sessionManager = SessionManager(api, tokenStore, GatewayClientFactory.json, "1.0.0-test") {
            userChanges.incrementAndGet()
        }
    }
}
