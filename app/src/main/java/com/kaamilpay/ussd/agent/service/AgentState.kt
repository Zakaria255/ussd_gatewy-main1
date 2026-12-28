package com.kaamilpay.ussd.agent.service

import com.kaamilpay.ussd.agent.job.JobProgress
import com.kaamilpay.ussd.agent.job.JobProgressListener
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update

/** What the service knows that the status screen and the notification show (Pu7-D-14). No PIN, no texts. */
data class AgentState(
    val isServiceRunning: Boolean = false,
    val lastHeartbeatAtMillis: Long? = null,
    val isOnline: Boolean = false,
    val currentJob: JobProgress? = null,
)

/** Holds [AgentState]; the loops write it, the screens read it. */
class AgentStateStore : JobProgressListener {
    private val mutableState = MutableStateFlow(AgentState())

    val state: StateFlow<AgentState> = mutableState.asStateFlow()

    fun markServiceRunning(running: Boolean) {
        mutableState.update { it.copy(isServiceRunning = running) }
    }

    fun markOnline(atMillis: Long) {
        mutableState.update { it.copy(isOnline = true, lastHeartbeatAtMillis = atMillis) }
    }

    fun markOffline() {
        mutableState.update { it.copy(isOnline = false) }
    }

    override fun onStep(progress: JobProgress) {
        mutableState.update { it.copy(currentJob = progress) }
    }

    override fun onJobEnded() {
        mutableState.update { it.copy(currentJob = null) }
    }
}
