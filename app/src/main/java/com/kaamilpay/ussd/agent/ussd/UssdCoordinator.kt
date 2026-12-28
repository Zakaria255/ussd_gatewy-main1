package com.kaamilpay.ussd.agent.ussd

import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/**
 * One USSD session at a time (S-13.3, Pu7-D-11): the SIM is guarded by a single mutex, held from the claim until the
 * dialog of that job is closed. Nothing else may open a USSD dialog while it is held.
 */
class UssdCoordinator {
    private val mutex = Mutex()

    /** True while a claim or a job holds the SIM. */
    val isBusy: Boolean
        get() = mutex.isLocked

    suspend fun <T> withSession(block: suspend () -> T): T = mutex.withLock { block() }
}
