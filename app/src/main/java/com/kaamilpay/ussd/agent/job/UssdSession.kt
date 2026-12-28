package com.kaamilpay.ussd.agent.job

import com.kaamilpay.ussd.agent.ussd.UssdDriver

/**
 * The memory of one job's USSD session: the last screen read in it (for `READ_RESULT` / `READ_AND_CANCEL`) and
 * whether the dialog was already closed. It lives as long as one [JobRunner.run] call and is never stored.
 */
class UssdSession(private val driver: UssdDriver) {

    var lastScreen: String? = null
        private set

    private var isClosed = false

    fun rememberScreen(text: String) {
        lastScreen = text
    }

    /** After a step without a screen nothing older may be reported as the result (S-13.2). */
    fun forgetScreen() {
        lastScreen = null
    }

    /** Closes the dialog once; later calls do nothing. */
    suspend fun close() {
        if (isClosed) {
            return
        }
        isClosed = true
        driver.cancel()
    }
}
