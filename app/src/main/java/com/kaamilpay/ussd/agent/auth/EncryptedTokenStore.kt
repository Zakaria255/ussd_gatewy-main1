package com.kaamilpay.ussd.agent.auth

import com.kaamilpay.ussd.agent.api.Session
import com.kaamilpay.ussd.agent.api.UserProfile
import com.kaamilpay.ussd.agent.config.KeyValueStore
import kotlinx.serialization.json.Json

/**
 * [TokenStore] over the encrypted key-value file (`EncryptedSharedPreferences`, a Keystore-backed AES key; built in
 * `AgentGraph`). Values are written with `commit()`, so a rotated refresh token is on disk before it is used.
 */
class EncryptedTokenStore(private val store: KeyValueStore, private val json: Json) : TokenStore {

    override val accessToken: String?
        get() = store.getString(ACCESS_TOKEN)

    override val refreshToken: String?
        get() = store.getString(REFRESH_TOKEN)

    override val user: UserProfile?
        get() = readUser()

    override val lastSignedInUserId: Long?
        get() = store.getString(LAST_USER_ID)?.toLongOrNull()

    override fun save(session: Session) {
        val refresh = session.refreshToken
        if (refresh != null) {
            store.putString(REFRESH_TOKEN, refresh)
        }
        store.putString(ACCESS_TOKEN, session.accessToken)
        store.putString(USER, json.encodeToString(UserProfile.serializer(), session.user))
        store.putString(LAST_USER_ID, session.user.id.toString())
    }

    override fun clear() {
        store.remove(ACCESS_TOKEN)
        store.remove(REFRESH_TOKEN)
        store.remove(USER)
    }

    private fun readUser(): UserProfile? {
        val text = store.getString(USER) ?: return null
        return try {
            json.decodeFromString(UserProfile.serializer(), text)
        } catch (exception: IllegalArgumentException) {
            null
        }
    }

    private companion object {
        const val ACCESS_TOKEN = "session.accessToken"
        const val REFRESH_TOKEN = "session.refreshToken"
        const val USER = "session.user"
        const val LAST_USER_ID = "session.lastUserId"
    }
}
