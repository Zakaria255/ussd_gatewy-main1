package com.kaamilpay.ussd.agent.config

import android.content.SharedPreferences
import androidx.core.content.edit

/**
 * The small key-value store behind the token store, the install id and the cached profile. On the phone it is an
 * `EncryptedSharedPreferences` file (Pu7-D-3, Pu7-D-4); unit tests use an in-memory map.
 */
interface KeyValueStore {
    fun getString(key: String): String?
    fun putString(key: String, value: String)
    fun remove(key: String)
}

/** [KeyValueStore] over a `SharedPreferences` file; `commit()` so a value is on disk before the call returns. */
class SharedPreferencesKeyValueStore(private val preferences: SharedPreferences) : KeyValueStore {

    override fun getString(key: String): String? = preferences.getString(key, null)

    override fun putString(key: String, value: String) {
        preferences.edit(commit = true) { putString(key, value) }
    }

    override fun remove(key: String) {
        preferences.edit(commit = true) { remove(key) }
    }
}
