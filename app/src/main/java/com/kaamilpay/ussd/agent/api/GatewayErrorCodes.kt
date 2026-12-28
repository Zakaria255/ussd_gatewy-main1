package com.kaamilpay.ussd.agent.api

/** The `KPU-` codes the agent acts on (contract §3). Every other code is shown and logged as it comes. */
object GatewayErrorCodes {
    const val ACCESS_TOKEN_EXPIRED = "KPU-1003"
    const val SESSION_ENDED = "KPU-1004"
    const val ACCOUNT_DISABLED = "KPU-1008"
    const val WRONG_CREDENTIALS = "KPU-1010"
    const val LOCKED = "KPU-1011"
    const val BOUND_TO_ANOTHER_PHONE = "KPU-1015"
    const val DEVICE_ID_INVALID = "KPU-1016"
    const val JOB_NOT_RUNNING = "KPU-4402"
    const val NOT_ALLOWED_CAPABILITY = "KPU-4404"
    const val RATE_LIMITED = "KPU-4901"
}
