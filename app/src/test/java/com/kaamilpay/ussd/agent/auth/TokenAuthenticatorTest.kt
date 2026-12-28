package com.kaamilpay.ussd.agent.auth

import com.kaamilpay.ussd.agent.api.ApiResult
import com.kaamilpay.ussd.agent.api.GatewayErrorCodes
import com.kaamilpay.ussd.agent.support.GatewayJson
import com.kaamilpay.ussd.agent.support.SessionStack
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.runTest
import okhttp3.mockwebserver.Dispatcher
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import okhttp3.mockwebserver.RecordedRequest
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import java.util.concurrent.atomic.AtomicInteger

/** AC-4: one refresh and one retry on `KPU-1003`, single flight, sign-out on `KPU-1004`, never for U-AUTH.01/02. */
class TokenAuthenticatorTest {

    private lateinit var server: MockWebServer

    @BeforeEach
    fun start() {
        server = MockWebServer()
        server.start()
    }

    @AfterEach
    fun stop() {
        server.shutdown()
    }

    @Test
    fun `an expired token is refreshed once and the call retried once`() = runTest {
        val stack = signedIn("old")
        server.enqueue(GatewayJson.error(401, GatewayErrorCodes.ACCESS_TOKEN_EXPIRED))
        server.enqueue(GatewayJson.ok(GatewayJson.session("new", refreshToken = "n".repeat(64))))
        server.enqueue(GatewayJson.ok(GatewayJson.PROFILE))

        val result = stack.gateway.profile()

        assertTrue(result is ApiResult.Success)
        server.takeRequest()
        val first = server.takeRequest()
        val refresh = server.takeRequest()
        val retry = server.takeRequest()
        assertEquals("Bearer old", first.getHeader("Authorization"))
        assertEquals("/api/ussd/v1/auth/refresh", refresh.path)
        assertNull(refresh.getHeader("Authorization"), "U-AUTH.02 is public")
        assertTrue(refresh.getHeader("X-Device-Id") != null, "u1 R-14: X-Device-Id on refresh")
        assertTrue(refresh.body.readUtf8().contains("r".repeat(64)))
        assertEquals("Bearer new", retry.getHeader("Authorization"))
        assertEquals("n".repeat(64), stack.tokenStore.refreshToken, "the rotated refresh token is stored")
        assertEquals(4, server.requestCount)
    }

    @Test
    fun `a second 401 after the retry is not refreshed again`() = runTest {
        val stack = signedIn("old")
        server.enqueue(GatewayJson.error(401, GatewayErrorCodes.ACCESS_TOKEN_EXPIRED))
        server.enqueue(GatewayJson.ok(GatewayJson.session("new")))
        server.enqueue(GatewayJson.error(401, GatewayErrorCodes.ACCESS_TOKEN_EXPIRED))

        val result = stack.gateway.profile()

        assertEquals(401, (result as ApiResult.GatewayError).httpStatus)
        assertEquals(4, server.requestCount, "sign-in, call, refresh, one retry")
    }

    @Test
    fun `ten parallel calls hitting 401 cause one refresh`() {
        val stack = signedIn("old")
        val refreshes = AtomicInteger()
        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                if (request.path == "/api/ussd/v1/auth/refresh") {
                    refreshes.incrementAndGet()
                    Thread.sleep(REFRESH_DELAY_MILLIS)
                    return GatewayJson.ok(GatewayJson.session("new"))
                }
                if (request.getHeader("Authorization") == "Bearer new") {
                    return GatewayJson.ok(GatewayJson.PROFILE)
                }
                return GatewayJson.error(401, GatewayErrorCodes.ACCESS_TOKEN_EXPIRED)
            }
        }

        val results = runBlocking(Dispatchers.IO) {
            (1..10).map { async { stack.gateway.profile() } }.awaitAll()
        }

        assertTrue(results.all { it is ApiResult.Success }, results.toString())
        assertEquals(1, refreshes.get())
    }

    @Test
    fun `KPU-1004 during the refresh deletes the tokens and signs out`() = runTest {
        val stack = signedIn("old")
        server.enqueue(GatewayJson.error(401, GatewayErrorCodes.ACCESS_TOKEN_EXPIRED))
        server.enqueue(GatewayJson.error(401, GatewayErrorCodes.SESSION_ENDED))

        val result = stack.gateway.profile()

        assertTrue(result is ApiResult.GatewayError)
        assertNull(stack.tokenStore.accessToken)
        assertNull(stack.tokenStore.refreshToken)
        assertEquals(SessionState.SignedOut(SignOutReason.SESSION_ENDED), stack.sessionManager.state.value)
    }

    @Test
    fun `KPU-1004 on a device call signs out without a refresh`() = runTest {
        val stack = signedIn("old")
        server.enqueue(GatewayJson.error(401, GatewayErrorCodes.SESSION_ENDED))

        stack.gateway.profile()

        assertEquals(2, server.requestCount, "sign-in and the call; no refresh")
        assertEquals(SessionState.SignedOut(SignOutReason.SESSION_ENDED), stack.sessionManager.state.value)
    }

    @Test
    fun `KPU-1008 and KPU-1015 on a device call sign out with their reason`() = runTest {
        val disabled = signedIn("old")
        server.enqueue(GatewayJson.error(403, GatewayErrorCodes.ACCOUNT_DISABLED))
        disabled.gateway.heartbeatOnce()
        assertEquals(SessionState.SignedOut(SignOutReason.ACCOUNT_DISABLED), disabled.sessionManager.state.value)

        val unbound = signedIn("old")
        server.enqueue(GatewayJson.error(403, GatewayErrorCodes.BOUND_TO_ANOTHER_PHONE))
        unbound.gateway.heartbeatOnce()
        assertEquals(SessionState.SignedOut(SignOutReason.BOUND_TO_ANOTHER_PHONE), unbound.sessionManager.state.value)
    }

    @Test
    fun `no refresh is attempted for the sign-in call itself`() = runTest {
        val stack = SessionStack(server)
        server.enqueue(GatewayJson.error(401, GatewayErrorCodes.ACCESS_TOKEN_EXPIRED))

        stack.sessionManager.signIn("evc-cashier-01", "p".toCharArray())

        assertEquals(1, server.requestCount)
    }

    @Test
    fun `no refresh is attempted for the refresh call itself`() {
        val stack = signedIn("old")
        server.enqueue(GatewayJson.error(401, GatewayErrorCodes.ACCESS_TOKEN_EXPIRED))

        val token = stack.sessionManager.refreshAfter("old")

        assertNull(token)
        assertEquals(2, server.requestCount, "sign-in and one refresh; the refresh's 401 is not refreshed")
    }

    private fun signedIn(accessToken: String): SessionStack {
        val stack = SessionStack(server)
        server.enqueue(GatewayJson.ok(GatewayJson.session(accessToken)))
        runBlocking { stack.sessionManager.signIn("evc-cashier-01", "p".toCharArray()) }
        return stack
    }

    private suspend fun com.kaamilpay.ussd.agent.api.DeviceGateway.heartbeatOnce() =
        heartbeat(com.kaamilpay.ussd.agent.api.HeartbeatRequest("1.0.0", null, true, true, 0))

    private companion object {
        const val REFRESH_DELAY_MILLIS = 200L
    }
}
