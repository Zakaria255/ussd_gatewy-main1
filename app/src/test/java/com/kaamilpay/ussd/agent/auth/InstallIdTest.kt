package com.kaamilpay.ussd.agent.auth

import com.kaamilpay.ussd.agent.support.InMemoryKeyValueStore
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNotEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import java.util.UUID

/** Pu7-D-3: a random UUID made once, kept across app restarts, new after the app's data is cleared. */
class InstallIdTest {

    @Test
    fun `the install id is a UUID that fits the gateway's header rule`() {
        val value = InstallId(InMemoryKeyValueStore()).value

        assertEquals(value, UUID.fromString(value).toString())
        assertTrue(value.matches(Regex("[A-Za-z0-9-]{16,64}")), "contract §1.3: 16-64 chars [A-Za-z0-9-]")
    }

    @Test
    fun `the same store gives the same id after an app restart`() {
        val store = InMemoryKeyValueStore()
        val first = InstallId(store).value
        val afterRestart = InstallId(store).value

        assertEquals(first, afterRestart)
    }

    @Test
    fun `cleared app data gives a new id`() {
        val first = InstallId(InMemoryKeyValueStore()).value
        val afterClear = InstallId(InMemoryKeyValueStore()).value

        assertNotEquals(first, afterClear)
    }
}
