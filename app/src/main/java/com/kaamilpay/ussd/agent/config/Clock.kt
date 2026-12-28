package com.kaamilpay.ussd.agent.config

/** The phone's wall clock in epoch milliseconds; tests pass a virtual one. */
fun interface Clock {
    fun nowMillis(): Long

    companion object {
        val SYSTEM: Clock = Clock { System.currentTimeMillis() }
    }
}
