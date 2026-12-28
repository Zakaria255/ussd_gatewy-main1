package com.kaamilpay.ussd.agent.auth

import com.kaamilpay.ussd.agent.api.GatewayErrorCodes
import com.kaamilpay.ussd.agent.support.GatewayJson
import com.kaamilpay.ussd.agent.support.SessionStack
import kotlinx.coroutines.test.runTest
import okhttp3.mockwebserver.MockWebServer
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import java.util.UUID

/** AC-3: sign-in sends the install id, stores both tokens, wipes the password, handles `KPU-1015`. */
class SessionManagerTest {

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
    fun `sign-in sends the install id and stores both tokens`() = runTest {
        val stack = SessionStack(server)
        server.enqueue(GatewayJson.ok(GatewayJson.session("access-1")))
        val password = "pa55word-from-operator".toCharArray()

        val result = stack.sessionManager.signIn("  EVC-Cashier-01 ", password)

        assertEquals(SignInResult.Success, result)
        val request = server.takeRequest()
        assertEquals("/api/ussd/v1/auth/login", request.path)
        val deviceId = request.getHeader("X-Device-Id")!!
        assertEquals(deviceId, UUID.fromString(deviceId).toString())
        assertNull(request.getHeader("Authorization"), "U-AUTH.01 is public")
        assertTrue(request.body.readUtf8().contains("\"username\":\"evc-cashier-01\""))
        assertEquals("access-1", stack.tokenStore.accessToken)
        assertEquals("r".repeat(64), stack.tokenStore.refreshToken)
        assertEquals(SessionState.SignedIn(stack.tokenStore.user!!), stack.sessionManager.state.value)
    }

    @Test
    fun `the password array is wiped after the call, also when it fails`() = runTest {
        val stack = SessionStack(server)
        server.enqueue(GatewayJson.error(401, GatewayErrorCodes.WRONG_CREDENTIALS))
        val password = "wrong".toCharArray()

        stack.sessionManager.signIn("evc-cashier-01", password)

        assertTrue(password.all { it == '\u0000' })
    }

    @Test
    fun `the install id stays the same across an app restart`() = runTest {
        val first = SessionStack(server)
        server.enqueue(GatewayJson.ok(GatewayJson.session("access-1")))
        first.sessionManager.signIn("evc-cashier-01", "p".toCharArray())
        val restarted = SessionStack(server, first.store)
        server.enqueue(GatewayJson.ok(GatewayJson.session("access-2")))
        restarted.sessionManager.signIn("evc-cashier-01", "p".toCharArray())

        val firstId = server.takeRequest().getHeader("X-Device-Id")
        val secondId = server.takeRequest().getHeader("X-Device-Id")

        assertEquals(firstId, secondId)
    }

    @Test
    fun `a restarted app is still signed in`() = runTest {
        val first = SessionStack(server)
        server.enqueue(GatewayJson.ok(GatewayJson.session("access-1")))
        first.sessionManager.signIn("evc-cashier-01", "p".toCharArray())

        val restarted = SessionStack(server, first.store)

        assertTrue(restarted.sessionManager.isSignedIn)
    }

    @Test
    fun `KPU-1015 says bound to another phone and stores nothing`() = runTest {
        val stack = SessionStack(server)
        server.enqueue(GatewayJson.error(403, GatewayErrorCodes.BOUND_TO_ANOTHER_PHONE))

        val result = stack.sessionManager.signIn("evc-cashier-01", "p".toCharArray())

        assertEquals(GatewayErrorCodes.BOUND_TO_ANOTHER_PHONE, (result as SignInResult.Refused).code)
        assertNull(stack.tokenStore.accessToken)
        assertNull(stack.tokenStore.refreshToken)
        assertNull(stack.tokenStore.user)
        assertEquals(SessionState.SignedOut(null), stack.sessionManager.state.value)
    }

    @Test
    fun `a login that is not a device login is refused and nothing is stored`() = runTest {
        val stack = SessionStack(server)
        server.enqueue(GatewayJson.ok(GatewayJson.session("access-1", refreshToken = null, userType = "SYSTEM")))

        val result = stack.sessionManager.signIn("kaamilpay-mobile", "p".toCharArray())

        assertEquals(SessionManager.NOT_A_DEVICE_LOGIN, (result as SignInResult.Refused).code)
        assertNull(stack.tokenStore.accessToken)
    }

    @Test
    fun `no network is a refusal without a code`() = runTest {
        val stack = SessionStack(server)
        server.shutdown()

        val result = stack.sessionManager.signIn("evc-cashier-01", "p".toCharArray())

        assertEquals(SignInResult.Refused(null, null), result)
    }

    @Test
    fun `a different user than last time clears the previous user's data, the same user does not`() = runTest {
        val stack = SessionStack(server)
        server.enqueue(GatewayJson.ok(GatewayJson.session("access-1", userId = 41)))
        server.enqueue(GatewayJson.ok(GatewayJson.session("access-2", userId = 41)))
        server.enqueue(GatewayJson.ok(GatewayJson.session("access-3", userId = 42)))

        stack.sessionManager.signIn("evc-cashier-01", "p".toCharArray())
        stack.sessionManager.signIn("evc-cashier-01", "p".toCharArray())
        assertEquals(1, stack.userChanges.get(), "first sign-in on a fresh install")
        stack.sessionManager.signIn("evc-cashier-02", "p".toCharArray())

        assertEquals(2, stack.userChanges.get())
    }

    @Test
    fun `sign-out calls U-AUTH-03 with the device id and the token, then deletes the tokens`() = runTest {
        val stack = SessionStack(server)
        server.enqueue(GatewayJson.ok(GatewayJson.session("access-1")))
        server.enqueue(GatewayJson.ok("null"))
        stack.sessionManager.signIn("evc-cashier-01", "p".toCharArray())

        stack.sessionManager.signOut()

        server.takeRequest()
        val logout = server.takeRequest()
        assertEquals("/api/ussd/v1/auth/logout", logout.path)
        assertEquals("Bearer access-1", logout.getHeader("Authorization"))
        assertTrue(logout.getHeader("X-Device-Id") != null, "u1 R-14: X-Device-Id on every device-token call")
        assertNull(stack.tokenStore.accessToken)
        assertEquals(SessionState.SignedOut(SignOutReason.USER_SIGNED_OUT), stack.sessionManager.state.value)
    }
}
