package com.kaamilpay.ussd.agent.auth

import com.kaamilpay.ussd.agent.config.KeyValueStore
import java.util.UUID

/**
 * The phone's install id (Pu7-D-3): a random UUID made at first start and kept in the encrypted store. It is sent as
 * `X-Device-Id` on sign-in, refresh and every call with a device token (contract §1.3, u1 R-14). Clearing the app's
 * data makes a new one, so an operator must unbind the login (UD-5).
 */
class InstallId(private val store: KeyValueStore) {

    val value: String by lazy { loadOrCreate() }

    private fun loadOrCreate(): String {
        val stored = store.getString(KEY)
        if (stored != null) {
            return stored
        }
        val created = UUID.randomUUID().toString()
        store.putString(KEY, created)
        return created
    }

    private companion object {
        const val KEY = "install.id"
    }
}
