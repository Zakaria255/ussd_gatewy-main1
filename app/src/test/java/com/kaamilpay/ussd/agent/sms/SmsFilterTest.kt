package com.kaamilpay.ussd.agent.sms

import com.kaamilpay.ussd.agent.support.TestProfiles
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Test

/** AC-5: only senders of the cached profile's listen list; trimmed, then compared exactly. */
class SmsFilterTest {

    private val filter = SmsFilter { TestProfiles.full() }

    @Test
    fun `a listed sender is kept`() {
        assertEquals("192", filter.listenedSenderId("192"))
        assertEquals("EVCPlus", filter.listenedSenderId("EVCPlus"))
    }

    @Test
    fun `a personal number is not kept`() {
        assertNull(filter.listenedSenderId("+252615000099"))
    }

    @Test
    fun `a sender differing only by case is not kept`() {
        assertNull(filter.listenedSenderId("evcplus"))
        assertNull(filter.listenedSenderId("EVCPLUS"))
    }

    @Test
    fun `spaces around the sender are trimmed and the trimmed sender is stored`() {
        assertEquals("EVCPlus", filter.listenedSenderId("  EVCPlus \n"))
    }

    @Test
    fun `spaces inside the sender are not removed`() {
        assertNull(filter.listenedSenderId("EVC Plus"))
    }

    @Test
    fun `without a cached profile nothing is kept`() {
        val withoutProfile = SmsFilter { null }

        assertNull(withoutProfile.listenedSenderId("192"))
    }

    @Test
    fun `a profile without listeners keeps nothing`() {
        val ussdOnly = SmsFilter { TestProfiles.ussdOnly() }

        assertNull(ussdOnly.listenedSenderId("192"))
    }

    @Test
    fun `an empty or missing sender is not kept`() {
        assertNull(filter.listenedSenderId(null))
        assertNull(filter.listenedSenderId("   "))
    }
}
