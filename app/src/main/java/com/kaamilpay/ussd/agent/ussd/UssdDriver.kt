package com.kaamilpay.ussd.agent.ussd

import kotlin.time.Duration

/**
 * What the job runner needs from the phone's USSD dialog (Pu7-D-8). The real one is [AccessibilityUssdDriver];
 * tests use a fake. It reports raw facts only and decides nothing (UD-10).
 */
interface UssdDriver {

    /** Accessibility service on, call permission granted, and no USSD dialog open that is not ours. */
    fun isReady(): Boolean

    /** Starts a new USSD session with [code] (`*712#`). False when the call could not be started. */
    suspend fun dial(code: String): Boolean

    /** Types [text] into the open dialog and presses its send button. */
    suspend fun sendInput(text: String): InputResult

    /**
     * Waits up to [timeout] for a **new** screen of this session: a text that differs from the previous screen, or
     * the same text in a recreated dialog. A timeout is [ScreenRead.NoScreen], never an older text (S-13.2).
     */
    suspend fun readScreen(timeout: Duration): ScreenRead

    /** Closes the dialog without sending anything (cancel button, else the system back action). */
    suspend fun cancel()
}

/** The answer of [UssdDriver.readScreen]. */
sealed interface ScreenRead {
    data class Screen(val text: String) : ScreenRead
    data object NoScreen : ScreenRead
    data object DialogClosed : ScreenRead
}

/** The answer of [UssdDriver.sendInput]. */
enum class InputResult {
    SENT,

    /** A dialog is open but has no input field or no send button with a known label. */
    REJECTED,

    /** No USSD dialog is open any more. */
    NO_DIALOG,
}
