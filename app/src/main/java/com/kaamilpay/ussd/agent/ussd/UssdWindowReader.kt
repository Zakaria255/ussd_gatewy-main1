package com.kaamilpay.ussd.agent.ussd

import android.view.accessibility.AccessibilityNodeInfo

/**
 * Reads the USSD dialog from the accessibility tree (ported from the old app's `UssdAccessibilityService`, which is
 * proven on real phones): find the dialog among all windows, take its text, find its input field and buttons.
 * Button labels come from the profile (`ussdSendLabels`, `ussdCancelLabels`), compared lower-case (Pu7-D-8).
 */
object UssdWindowReader {

    private const val BUTTON = "Button"
    private const val EDIT_TEXT = "EditText"
    private val DIALER_KEY = Regex("[0-9*#]")

    /**
     * A window is the USSD dialog when it has no dialer keys and either a send button, or an input field with a
     * cancel button. A progress popup ("USSD code running…") with only a cancel button is not a screen.
     */
    fun isUssdDialog(root: AccessibilityNodeInfo, labels: UssdLabels): Boolean {
        val buttonLabels = buttons(root).map { labelOf(it) }
        if (buttonLabels.any { DIALER_KEY.matches(it) }) {
            return false
        }
        val hasSend = buttonLabels.any { it in labels.send }
        val hasCancel = buttonLabels.any { it in labels.cancel }
        val hasInput = inputField(root) != null
        return hasSend || (hasInput && hasCancel)
    }

    /** Searches the active window first, then every window (an open keyboard can be the active one, Samsung). */
    fun findDialog(activeRoot: AccessibilityNodeInfo?, allRoots: List<AccessibilityNodeInfo>, labels: UssdLabels): AccessibilityNodeInfo? {
        if (activeRoot != null && isUssdDialog(activeRoot, labels)) {
            return activeRoot
        }
        return allRoots.firstOrNull { isUssdDialog(it, labels) }
    }

    /**
     * The dialog's message: every text that is not a button and not the input field, top to bottom. The input
     * field is left out on purpose: right after a PIN is typed it holds the PIN.
     */
    fun screenText(root: AccessibilityNodeInfo): String {
        val lines = mutableListOf<String>()
        collectTexts(root, lines)
        return lines.joinToString("\n").trim()
    }

    fun inputField(root: AccessibilityNodeInfo): AccessibilityNodeInfo? = nodesOfClass(root, EDIT_TEXT).firstOrNull()

    fun buttonWithLabel(root: AccessibilityNodeInfo, wanted: Set<String>): AccessibilityNodeInfo? =
        buttons(root).firstOrNull { labelOf(it) in wanted }

    private fun buttons(root: AccessibilityNodeInfo): List<AccessibilityNodeInfo> = nodesOfClass(root, BUTTON)

    private fun labelOf(button: AccessibilityNodeInfo): String = button.text?.toString()?.trim()?.lowercase().orEmpty()

    private fun collectTexts(node: AccessibilityNodeInfo, lines: MutableList<String>) {
        val className = node.className?.toString().orEmpty()
        val isControl = className.contains(BUTTON) || className.contains(EDIT_TEXT)
        val text = node.text?.toString()?.trim()
        if (!isControl && !text.isNullOrEmpty()) {
            lines.add(text)
        }
        for (index in 0 until node.childCount) {
            val child = node.getChild(index) ?: continue
            collectTexts(child, lines)
        }
    }

    private fun nodesOfClass(node: AccessibilityNodeInfo, shortName: String): List<AccessibilityNodeInfo> {
        val found = mutableListOf<AccessibilityNodeInfo>()
        if (node.className?.contains(shortName) == true) {
            found.add(node)
        }
        for (index in 0 until node.childCount) {
            val child = node.getChild(index) ?: continue
            found.addAll(nodesOfClass(child, shortName))
        }
        return found
    }
}

/** The profile's button labels, lower-case and trimmed. */
data class UssdLabels(val send: Set<String>, val cancel: Set<String>) {
    companion object {
        fun of(sendLabels: List<String>, cancelLabels: List<String>) = UssdLabels(
            send = sendLabels.map { it.trim().lowercase() }.filter { it.isNotEmpty() }.toSet(),
            cancel = cancelLabels.map { it.trim().lowercase() }.filter { it.isNotEmpty() }.toSet(),
        )

        val NONE = UssdLabels(emptySet(), emptySet())
    }
}
