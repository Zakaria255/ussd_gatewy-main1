package com.kaamilpay.ussd.agent.ussd

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withTimeoutOrNull
import kotlin.time.Duration

/**
 * Decides when the USSD dialog shows a **new** screen (Pu7-D-8, S-13.2). The accessibility service reports what it
 * sees as often as it likes; [awaitNewScreen] returns only a screen whose text differs from the previous screen of
 * this session, or the same text in a recreated dialog (another window id). A timeout returns null, never an older
 * text: the old app's "use the last known screen" is deliberately not here.
 */
class UssdScreenTracker {

    private data class Observation(val text: String, val dialogId: Int)

    private val latest = MutableStateFlow<Observation?>(null)

    @Volatile
    private var consumed: Observation? = null

    @Volatile
    var isSessionActive: Boolean = false
        private set

    /** A new USSD session (a dial): nothing seen so far counts. */
    fun startSession() {
        consumed = null
        latest.value = null
        isSessionActive = true
    }

    fun endSession() {
        isSessionActive = false
        latest.value = null
    }

    /** Called by the accessibility service for every look at the dialog. */
    fun onScreen(text: String, dialogId: Int) {
        if (!isSessionActive || text.isBlank()) {
            return
        }
        latest.value = Observation(text, dialogId)
    }

    suspend fun awaitNewScreen(timeout: Duration): String? {
        val found = withTimeoutOrNull(timeout) {
            latest.first { observation -> observation != null && isNew(observation) }
        } ?: return null
        consumed = found
        return found.text
    }

    private fun isNew(observation: Observation): Boolean {
        val previous = consumed ?: return true
        return observation.text != previous.text || observation.dialogId != previous.dialogId
    }
}
