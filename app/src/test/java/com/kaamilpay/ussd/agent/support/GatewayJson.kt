package com.kaamilpay.ussd.agent.support

import okhttp3.mockwebserver.MockResponse

/** Gateway answers as JSON text for MockWebServer tests (contract §2 envelope). */
object GatewayJson {

    fun ok(data: String): MockResponse = MockResponse()
        .setResponseCode(200)
        .setHeader("Content-Type", "application/json")
        .setBody("""{"traceId":"t1","status":{"code":"OK","message":"OK"},"data":$data}""")

    fun error(httpStatus: Int, code: String): MockResponse = MockResponse()
        .setResponseCode(httpStatus)
        .setHeader("Content-Type", "application/json")
        .setBody("""{"traceId":"t1","status":{"code":"$code","message":"message of $code"},"data":null}""")

    fun session(accessToken: String, refreshToken: String? = "r".repeat(64), userId: Long = 41, userType: String = "DEVICE"): String {
        val refresh = if (refreshToken == null) "null" else "\"$refreshToken\""
        return """
            {"tokenType":"Bearer","accessToken":"$accessToken","accessTokenExpiresAt":"2026-11-20T10:10:00.000Z",
             "refreshToken":$refresh,"refreshTokenExpiresAt":"2026-12-20T10:00:00.000Z",
             "user":{"id":$userId,"username":"evc-cashier-01","fullName":"EVC cashier 1","userType":"$userType",
                     "clientId":3,"clientCode":"KAAMILPAY","deviceId":9,"deviceCode":"EVC-01"}}
        """.trimIndent()
    }

    const val PROFILE: String = """
        {"deviceCode":"EVC-01","name":"EVC cashier 1","clientCode":"KAAMILPAY",
         "ussd":{"providerCode":"EVC_PLUS","phoneNumber":"252615000001","canExecutePayout":true,
                 "canExecuteNameCheck":true,"isPinSet":true},
         "payinListeners":[{"providerCode":"EVC_PLUS","senderIds":["192"],"walletPhoneNumber":"252615000001"}],
         "settings":{"heartbeatSeconds":30,"claimPollSeconds":5,"ussdStepTimeoutSeconds":20,"smsBatchSize":10,
                     "ussdSendLabels":["send","ok"],"ussdCancelLabels":["cancel"]},
         "profileVersion":4}
    """
}
