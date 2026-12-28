package com.kaamilpay.ussd.agent.ui.status

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.kaamilpay.ussd.agent.api.DeviceProfile
import com.kaamilpay.ussd.agent.api.UserProfile
import com.kaamilpay.ussd.agent.auth.SessionManager
import com.kaamilpay.ussd.agent.auth.SessionState
import com.kaamilpay.ussd.agent.config.DeviceSettingsStore
import com.kaamilpay.ussd.agent.job.JobProgress
import com.kaamilpay.ussd.agent.service.AgentState
import com.kaamilpay.ussd.agent.service.AgentStateStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch

/**
 * Everything the status screen shows (Pu7-D-14): state, not data. Phone numbers only as their last 3 digits, no
 * customer names, no SMS texts, never a step's input value.
 */
data class StatusUiState(
    val deviceCode: String? = null,
    val deviceName: String? = null,
    val clientCode: String? = null,
    val canPayout: Boolean = false,
    val canNameCheck: Boolean = false,
    val smsProviders: List<String> = emptyList(),
    val ussdPhoneEnding: String? = null,
    val isOnline: Boolean = false,
    val lastHeartbeatAtMillis: Long? = null,
    val outboxCount: Int = 0,
    val currentJob: JobProgress? = null,
    val jobsPaused: Boolean = false,
    val smsPaused: Boolean = false,
) {
    companion object {
        private const val VISIBLE_DIGITS = 3

        fun from(
            user: UserProfile?,
            profile: DeviceProfile?,
            agent: AgentState,
            outboxCount: Int,
            jobsPaused: Boolean,
            smsPaused: Boolean,
        ) = StatusUiState(
            deviceCode = profile?.deviceCode ?: user?.deviceCode,
            deviceName = profile?.name,
            clientCode = profile?.clientCode ?: user?.clientCode,
            canPayout = profile?.ussd?.canExecutePayout == true,
            canNameCheck = profile?.ussd?.canExecuteNameCheck == true,
            smsProviders = profile?.payinListeners?.map { it.providerCode }.orEmpty(),
            ussdPhoneEnding = profile?.ussd?.phoneNumber?.let { maskPhone(it) },
            isOnline = agent.isOnline,
            lastHeartbeatAtMillis = agent.lastHeartbeatAtMillis,
            outboxCount = outboxCount,
            currentJob = agent.currentJob,
            jobsPaused = jobsPaused,
            smsPaused = smsPaused,
        )

        fun maskPhone(number: String): String = "•••" + number.takeLast(VISIBLE_DIGITS)
    }
}

class StatusViewModel(
    private val sessionManager: SessionManager,
    private val settings: DeviceSettingsStore,
    agentState: AgentStateStore,
    outboxCount: Flow<Int>,
) : ViewModel() {

    val state: StateFlow<StatusUiState> = combine(
        agentState.state,
        settings.profile,
        outboxCount,
        settings.jobsPaused,
        settings.smsPaused,
    ) { agent, profile, count, jobsPaused, smsPaused ->
        StatusUiState.from(sessionManager.state.value.userOrNull(), profile, agent, count, jobsPaused, smsPaused)
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(STOP_TIMEOUT_MILLIS), StatusUiState())

    fun setJobsRunning(running: Boolean) {
        settings.setJobsPaused(!running)
    }

    fun setSmsForwarding(forwarding: Boolean) {
        settings.setSmsPaused(!forwarding)
    }

    fun signOut() {
        viewModelScope.launch(Dispatchers.IO) { sessionManager.signOut() }
    }

    private companion object {
        const val STOP_TIMEOUT_MILLIS = 5_000L
    }
}

private fun SessionState.userOrNull(): UserProfile? = (this as? SessionState.SignedIn)?.user
