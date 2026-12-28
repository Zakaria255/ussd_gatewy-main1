package com.kaamilpay.ussd.agent.ussd

import com.kaamilpay.ussd.agent.config.LocalTimings
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlin.time.Duration

/**
 * The real [UssdDriver]: dials with [UssdDialer], reads and drives the dialog through [UssdAccessibilityService],
 * and leaves the "is this a new screen" question to [UssdScreenTracker]. Accessibility calls run on the main thread.
 */
class AccessibilityUssdDriver(
    private val dialer: UssdDialer,
    private val tracker: UssdScreenTracker,
) : UssdDriver {

    private val service: UssdAccessibilityService?
        get() = UssdAccessibilityService.instance

    override fun isReady(): Boolean {
        val running = service ?: return false
        if (!dialer.hasCallPermission()) {
            return false
        }
        if (tracker.isSessionActive) {
            return true
        }
        return !running.isDialogOpen()
    }

    override suspend fun dial(code: String): Boolean {
        tracker.startSession()
        val started = withContext(Dispatchers.Main) { dialer.dial(code) }
        if (!started) {
            tracker.endSession()
        }
        return started
    }

    override suspend fun sendInput(text: String): InputResult = withContext(Dispatchers.Main) {
        service?.typeAndSend(text) ?: InputResult.NO_DIALOG
    }

    override suspend fun readScreen(timeout: Duration): ScreenRead = coroutineScope {
        val poller = launch { pollDialog() }
        val text = tracker.awaitNewScreen(timeout)
        poller.cancel()
        if (text == null) ScreenRead.NoScreen else ScreenRead.Screen(text)
    }

    override suspend fun cancel() {
        withContext(Dispatchers.Main) { service?.closeDialog() }
        tracker.endSession()
    }

    /** A dialog that does not change raises no event; look at it regularly while a step waits (old app: 200 ms). */
    private suspend fun pollDialog() {
        while (currentCoroutineContext().isActive) {
            withContext(Dispatchers.Main) { service?.scan() }
            delay(LocalTimings.screenPollInterval)
        }
    }
}
