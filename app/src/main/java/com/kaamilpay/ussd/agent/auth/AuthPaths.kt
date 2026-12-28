package com.kaamilpay.ussd.agent.auth

import okhttp3.HttpUrl

/** U-AUTH.01 and U-AUTH.02 are public: no Bearer token, and never refreshed on a 401 (AC-4). */
object AuthPaths {
    private const val LOGIN_SUFFIX = "/auth/login"
    private const val REFRESH_SUFFIX = "/auth/refresh"

    fun isPublic(url: HttpUrl): Boolean {
        val path = url.encodedPath
        return path.endsWith(LOGIN_SUFFIX) || path.endsWith(REFRESH_SUFFIX)
    }
}
