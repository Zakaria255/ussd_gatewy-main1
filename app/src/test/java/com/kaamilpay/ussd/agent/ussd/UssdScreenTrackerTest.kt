package com.kaamilpay.ussd.agent.ussd

import kotlinx.coroutines.async
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Test
import kotlin.time.Duration.Companion.seconds

/** Pu7-D-8: a screen is new only when its text changed or the dialog was recreated; a timeout is never an old text. */
class UssdScreenTrackerTest {

    private val tracker = UssdScreenTracker()

    @Test
    fun `the first screen of a session is new`() = runTest {
        tracker.startSession()
        tracker.onScreen("Fadlan Geli PIN-kaaga", 7)

        assertEquals("Fadlan Geli PIN-kaaga", tracker.awaitNewScreen(20.seconds))
    }

    @Test
    fun `the same text in the same dialog is not a new screen - the wait times out with nothing`() = runTest {
        tracker.startSession()
        tracker.onScreen("Fadlan Geli PIN-kaaga", 7)
        tracker.awaitNewScreen(20.seconds)
        tracker.onScreen("Fadlan Geli PIN-kaaga", 7)

        assertNull(tracker.awaitNewScreen(20.seconds))
    }

    @Test
    fun `the same text in a recreated dialog is a new screen`() = runTest {
        tracker.startSession()
        tracker.onScreen("Fadlan Geli PIN-kaaga", 7)
        tracker.awaitNewScreen(20.seconds)
        tracker.onScreen("Fadlan Geli PIN-kaaga", 8)

        assertEquals("Fadlan Geli PIN-kaaga", tracker.awaitNewScreen(20.seconds))
    }

    @Test
    fun `a changed text arriving during the wait is returned`() = runTest {
        tracker.startSession()
        tracker.onScreen("Menu", 7)
        tracker.awaitNewScreen(20.seconds)

        val waiting = async { tracker.awaitNewScreen(20.seconds) }
        runCurrent()
        advanceTimeBy(3_000)
        tracker.onScreen("Fadlan Geli Mobile-ka", 7)

        assertEquals("Fadlan Geli Mobile-ka", waiting.await())
    }

    @Test
    fun `screens outside a session and blank texts are ignored`() = runTest {
        tracker.onScreen("left over from a call", 3)
        tracker.startSession()
        tracker.onScreen("   ", 3)

        assertNull(tracker.awaitNewScreen(5.seconds))
    }

    @Test
    fun `a new session forgets the previous one`() = runTest {
        tracker.startSession()
        tracker.onScreen("Fadlan Geli PIN-kaaga", 7)
        tracker.awaitNewScreen(20.seconds)
        tracker.endSession()

        tracker.startSession()
        tracker.onScreen("Fadlan Geli PIN-kaaga", 7)

        assertEquals("Fadlan Geli PIN-kaaga", tracker.awaitNewScreen(20.seconds))
    }
}
