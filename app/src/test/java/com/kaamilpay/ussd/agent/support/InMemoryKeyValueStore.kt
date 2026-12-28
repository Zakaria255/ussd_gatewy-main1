package com.kaamilpay.ussd.agent.support

import com.kaamilpay.ussd.agent.config.KeyValueStore
import java.util.concurrent.ConcurrentHashMap

/** The encrypted preferences file in tests: same contract, kept in a map. Sharing one instance = an app restart. */
class InMemoryKeyValueStore : KeyValueStore {
    val values = ConcurrentHashMap<String, String>()

    override fun getString(key: String): String? = values[key]

    override fun putString(key: String, value: String) {
        values[key] = value
    }

    override fun remove(key: String) {
        values.remove(key)
    }
}
