package com.kaamilpay.ussd.agent.auth

import com.kaamilpay.ussd.agent.api.UserProfile

/** Signed in as a device user, or signed out with the reason the sign-in screen shows (Pu7-D-4). */
sealed interface SessionState {
    data class SignedIn(val user: UserProfile) : SessionState
    data class SignedOut(val reason: SignOutReason?) : SessionState
}

enum class SignOutReason {
    /** The cashier pressed sign out. */
    USER_SIGNED_OUT,

    /** KPU-1004 (revoked, refresh reused, 30 days over) or another token error: sign in again. */
    SESSION_ENDED,

    /** KPU-1008: login, phone or client switched off by an operator. */
    ACCOUNT_DISABLED,

    /** KPU-1015: the login is bound to another install; an operator must unbind it. */
    BOUND_TO_ANOTHER_PHONE,
}

/** The answer of a sign-in attempt; [Refused.code] is the gateway code (null when the gateway was not reached). */
sealed interface SignInResult {
    data object Success : SignInResult
    data class Refused(val code: String?, val gatewayMessage: String?) : SignInResult
}
