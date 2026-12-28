package com.kaamilpay.ussd.agent.auth

import com.kaamilpay.ussd.agent.api.Session
import com.kaamilpay.ussd.agent.api.UserProfile

/**
 * Where the device session lives between app starts (Pu7-D-4, S-13.4): access token, refresh token and the signed-in
 * user. The password and the PIN never come here. [lastSignedInUserId] survives a sign-out: the next sign-in of a
 * different user deletes the SMS outbox of the previous one (requirements §6).
 */
interface TokenStore {
    val accessToken: String?
    val refreshToken: String?
    val user: UserProfile?
    val lastSignedInUserId: Long?

    /** Stores a new session (sign-in or refresh) and remembers its user as the last signed-in one. */
    fun save(session: Session)

    /** Deletes the tokens and the user; keeps [lastSignedInUserId]. */
    fun clear()
}
