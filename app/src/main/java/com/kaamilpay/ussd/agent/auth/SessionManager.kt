package com.kaamilpay.ussd.agent.auth

import com.kaamilpay.ussd.agent.api.ApiResult
import com.kaamilpay.ussd.agent.api.GatewayApi
import com.kaamilpay.ussd.agent.api.GatewayErrorCodes
import com.kaamilpay.ussd.agent.api.LoginRequest
import com.kaamilpay.ussd.agent.api.RefreshRequest
import com.kaamilpay.ussd.agent.api.Session
import com.kaamilpay.ussd.agent.api.callGateway
import com.kaamilpay.ussd.agent.api.callGatewayWithoutData
import com.kaamilpay.ussd.agent.api.executeGateway
import com.kaamilpay.ussd.agent.log.AgentLog
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.json.Json

/**
 * The device session (U-AUTH.01–03, Pu7-D-4): sign-in with phone binding, the single-flight token refresh used by
 * [TokenAuthenticator], and the end of the session on `KPU-1004`, `KPU-1008` or `KPU-1015`.
 *
 * [onUserChanged] runs when a different user signs in than the last one: it deletes the previous user's outbox and
 * cached profile (requirements §6).
 */
class SessionManager(
    private val api: GatewayApi,
    private val tokenStore: TokenStore,
    private val json: Json,
    private val appVersion: String,
    private val onUserChanged: () -> Unit,
) {
    private val refreshLock = Any()
    private val mutableState = MutableStateFlow(initialState())

    val state: StateFlow<SessionState> = mutableState.asStateFlow()

    val isSignedIn: Boolean
        get() = mutableState.value is SessionState.SignedIn

    /** U-AUTH.01. The password array is wiped before this returns, whatever the outcome. */
    suspend fun signIn(username: String, password: CharArray): SignInResult {
        try {
            val request = LoginRequest(username.trim().lowercase(), String(password), appVersion)
            val result = callGateway(json) { api.login(request) }
            return when (result) {
                is ApiResult.Success -> accept(result.data)
                is ApiResult.GatewayError -> SignInResult.Refused(result.code, result.message)
                is ApiResult.NetworkError -> SignInResult.Refused(null, null)
            }
        } finally {
            password.fill(WIPED)
        }
    }

    /**
     * Called by the authenticator after a 401 `KPU-1003`. One refresh at a time: a caller whose token was already
     * replaced by another thread's refresh gets the new token without a second refresh (the gateway ends the
     * session when an old refresh token is presented again). Returns the token to retry with, or null.
     */
    fun refreshAfter(failedAccessToken: String?): String? {
        synchronized(refreshLock) {
            return refreshWhileLocked(failedAccessToken)
        }
    }

    private fun refreshWhileLocked(failedAccessToken: String?): String? {
        val current = tokenStore.accessToken ?: return null
        if (current != failedAccessToken) {
            return current
        }
        val refreshToken = tokenStore.refreshToken
        if (refreshToken == null) {
            endSession(SignOutReason.SESSION_ENDED)
            return null
        }
        val result = executeGateway(json) { api.refresh(RefreshRequest(refreshToken)) }
        return when (result) {
            is ApiResult.Success -> storeRefreshed(result.data)
            is ApiResult.GatewayError -> refreshRefused(result)
            is ApiResult.NetworkError -> null
        }
    }

    /** Ends the session for a gateway code that says so; other codes change nothing. */
    fun endSessionFor(code: String?) {
        val reason = signOutReasonFor(code) ?: return
        endSession(reason)
    }

    /** Deletes the tokens and tells everyone (service, screens) that the phone is signed out. */
    fun endSession(reason: SignOutReason) {
        tokenStore.clear()
        if (mutableState.value is SessionState.SignedIn) {
            AgentLog.info(TAG, "Session ended: $reason")
        }
        mutableState.value = SessionState.SignedOut(reason)
    }

    /** U-AUTH.03, best effort: the tokens are deleted even when the gateway cannot be reached. */
    suspend fun signOut() {
        if (tokenStore.accessToken != null) {
            callGatewayWithoutData(json) { api.logout() }
        }
        endSession(SignOutReason.USER_SIGNED_OUT)
    }

    private fun accept(session: Session): SignInResult {
        val isDeviceLogin = session.user.userType == DEVICE_USER_TYPE && session.refreshToken != null
        if (!isDeviceLogin) {
            return SignInResult.Refused(NOT_A_DEVICE_LOGIN, null)
        }
        if (tokenStore.lastSignedInUserId != session.user.id) {
            onUserChanged()
        }
        tokenStore.save(session)
        mutableState.value = SessionState.SignedIn(session.user)
        AgentLog.info(TAG, "Signed in as device ${session.user.deviceCode}")
        return SignInResult.Success
    }

    private fun storeRefreshed(session: Session): String {
        tokenStore.save(session)
        AgentLog.info(TAG, "Access token refreshed")
        return session.accessToken
    }

    private fun refreshRefused(error: ApiResult.GatewayError): String? {
        if (error.isRetryable) {
            return null
        }
        endSession(signOutReasonFor(error.code) ?: SignOutReason.SESSION_ENDED)
        return null
    }

    private fun initialState(): SessionState {
        val user = tokenStore.user
        if (user == null || tokenStore.accessToken == null) {
            return SessionState.SignedOut(null)
        }
        return SessionState.SignedIn(user)
    }

    companion object {
        private const val TAG = "Session"
        private const val DEVICE_USER_TYPE = "DEVICE"
        private const val WIPED = '\u0000'

        /** Not a gateway code: a SYSTEM or ADMIN login typed into the phone. */
        const val NOT_A_DEVICE_LOGIN = "NOT-A-DEVICE-LOGIN"

        fun signOutReasonFor(code: String?): SignOutReason? = when (code) {
            GatewayErrorCodes.SESSION_ENDED -> SignOutReason.SESSION_ENDED
            GatewayErrorCodes.ACCOUNT_DISABLED -> SignOutReason.ACCOUNT_DISABLED
            GatewayErrorCodes.BOUND_TO_ANOTHER_PHONE -> SignOutReason.BOUND_TO_ANOTHER_PHONE
            else -> null
        }
    }
}
