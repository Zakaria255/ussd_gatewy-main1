package com.kaamilpay.ussd.agent.config

import com.kaamilpay.ussd.agent.api.DeviceProfile
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.Json

/**
 * The server-sent settings (U-DEV.01 `DeviceProfile`, S-13.6) kept on the phone, so the SMS receiver knows the sender
 * list after a reboot or while signed out (requirements §6), plus the two local pause switches of the status screen
 * (Pu7-D-14). Stored in the encrypted key-value file.
 */
class DeviceSettingsStore(private val store: KeyValueStore, private val json: Json) {

    private val mutableProfile = MutableStateFlow(loadProfile())
    private val mutableJobsPaused = MutableStateFlow(store.getString(JOBS_PAUSED) == TRUE)
    private val mutableSmsPaused = MutableStateFlow(store.getString(SMS_PAUSED) == TRUE)

    val profile: StateFlow<DeviceProfile?> = mutableProfile.asStateFlow()
    val jobsPaused: StateFlow<Boolean> = mutableJobsPaused.asStateFlow()
    val smsPaused: StateFlow<Boolean> = mutableSmsPaused.asStateFlow()

    val current: DeviceProfile?
        get() = mutableProfile.value

    fun save(profile: DeviceProfile) {
        store.putString(PROFILE, json.encodeToString(DeviceProfile.serializer(), profile))
        mutableProfile.value = profile
    }

    fun clear() {
        store.remove(PROFILE)
        mutableProfile.value = null
    }

    fun setJobsPaused(paused: Boolean) {
        store.putString(JOBS_PAUSED, paused.toString())
        mutableJobsPaused.value = paused
    }

    fun setSmsPaused(paused: Boolean) {
        store.putString(SMS_PAUSED, paused.toString())
        mutableSmsPaused.value = paused
    }

    private fun loadProfile(): DeviceProfile? {
        val text = store.getString(PROFILE) ?: return null
        return try {
            json.decodeFromString(DeviceProfile.serializer(), text)
        } catch (exception: SerializationException) {
            null
        }
    }

    private companion object {
        const val PROFILE = "device.profile"
        const val JOBS_PAUSED = "local.jobsPaused"
        const val SMS_PAUSED = "local.smsPaused"
        const val TRUE = "true"
    }
}
