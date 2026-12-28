package com.kaamilpay.ussd.agent.api

import kotlinx.serialization.Serializable

/** U-AUTH.01 request. The password is turned into a String only for the call (Pu7-D-4). */
@Serializable
data class LoginRequest(
    val username: String,
    val password: String,
    val appVersion: String,
) {
    override fun toString(): String = "LoginRequest(username=$username, password=***, appVersion=$appVersion)"
}

/** U-AUTH.02 request. */
@Serializable
data class RefreshRequest(
    val refreshToken: String,
) {
    override fun toString(): String = "RefreshRequest(refreshToken=***)"
}

/** Contract §5.0 `Session` (U-AUTH.01, U-AUTH.02). */
@Serializable
data class Session(
    val tokenType: String,
    val accessToken: String,
    val accessTokenExpiresAt: String,
    val refreshToken: String? = null,
    val refreshTokenExpiresAt: String? = null,
    val user: UserProfile,
) {
    override fun toString(): String = "Session(user=$user, accessTokenExpiresAt=$accessTokenExpiresAt)"
}

/** Contract §5.0 `UserProfile` (U-AUTH.04 and inside `Session`). */
@Serializable
data class UserProfile(
    val id: Long,
    val username: String,
    val fullName: String,
    val userType: String,
    val clientId: Long? = null,
    val clientCode: String? = null,
    val deviceId: Long? = null,
    val deviceCode: String? = null,
)
