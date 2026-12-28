package com.kaamilpay.ussd.agent.config

import kotlin.time.Duration

/**
 * A doubling wait between retries: `first`, 2 × `first`, … capped at `max`. `reset()` after a success.
 * Not thread-safe: each loop owns its own instance.
 */
class Backoff(private val first: Duration, private val max: Duration) {
    private var current: Duration = first

    fun next(): Duration {
        val wait = current
        current = minOf(current * 2, max)
        return wait
    }

    fun reset() {
        current = first
    }
}
