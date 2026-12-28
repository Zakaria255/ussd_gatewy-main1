package com.kaamilpay.ussd.agent.ussd

import android.accessibilityservice.AccessibilityService
import android.os.Bundle
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import com.kaamilpay.ussd.agent.AgentApplication
import com.kaamilpay.ussd.agent.log.AgentLog

/**
 * The phone's eyes and fingers on the USSD dialog (Pu7-D-8). While a USSD session is open it tells the
 * [UssdScreenTracker] what the dialog shows; on request it types into the dialog and presses send, or closes it.
 * It never decides what to type: the job runner does, from the gateway's steps. All calls run on the main thread.
 */
class UssdAccessibilityService : AccessibilityService() {

    private val tracker: UssdScreenTracker
        get() = (application as AgentApplication).graph.screenTracker

    private val labels: UssdLabels
        get() = (application as AgentApplication).graph.ussdLabels()

    override fun onServiceConnected() {
        instance = this
        AgentLog.info(TAG, "Accessibility service connected")
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent) {
        if (!tracker.isSessionActive) {
            return
        }
        scan()
    }

    /** Looks at the dialog now and reports its text; also called by the driver's poll (static dialogs). */
    fun scan() {
        val dialog = findDialog() ?: return
        tracker.onScreen(UssdWindowReader.screenText(dialog), dialog.windowId)
    }

    fun isDialogOpen(): Boolean = findDialog() != null

    fun typeAndSend(text: String): InputResult {
        val dialog = findDialog() ?: return InputResult.NO_DIALOG
        val field = UssdWindowReader.inputField(dialog) ?: return InputResult.REJECTED
        val sendButton = UssdWindowReader.buttonWithLabel(dialog, labels.send) ?: return InputResult.REJECTED
        val arguments = Bundle()
        arguments.putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, text)
        val typed = field.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, arguments)
        if (!typed) {
            return InputResult.REJECTED
        }
        val pressed = sendButton.performAction(AccessibilityNodeInfo.ACTION_CLICK)
        if (!pressed) {
            return InputResult.REJECTED
        }
        return InputResult.SENT
    }

    /** Presses a cancel button; a dialog without one is closed with the system back action (sends nothing). */
    fun closeDialog() {
        val dialog = findDialog() ?: return
        val cancelButton = UssdWindowReader.buttonWithLabel(dialog, labels.cancel)
        if (cancelButton != null && cancelButton.performAction(AccessibilityNodeInfo.ACTION_CLICK)) {
            return
        }
        performGlobalAction(GLOBAL_ACTION_BACK)
    }

    private fun findDialog(): AccessibilityNodeInfo? {
        val allRoots = try {
            windows.mapNotNull { it.root }
        } catch (exception: SecurityException) {
            emptyList()
        }
        return UssdWindowReader.findDialog(rootInActiveWindow, allRoots, labels)
    }

    override fun onInterrupt() {
        AgentLog.warn(TAG, "Accessibility service interrupted")
    }

    override fun onDestroy() {
        instance = null
        AgentLog.warn(TAG, "Accessibility service stopped")
        super.onDestroy()
    }

    companion object {
        private const val TAG = "UssdService"

        /** The running service, or null when the operator has not switched it on. */
        @Volatile
        var instance: UssdAccessibilityService? = null
            private set
    }
}
