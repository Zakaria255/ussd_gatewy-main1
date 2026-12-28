package com.kaamilpay.ussd.agent.ui.activity

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.kaamilpay.ussd.agent.config.ContractLimits
import com.kaamilpay.ussd.agent.data.EventLogDao
import com.kaamilpay.ussd.agent.data.EventLogEntity
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.stateIn

/** The last 200 activity lines (Pu7-D-14), newest first. */
class ActivityViewModel(eventLog: EventLogDao) : ViewModel() {

    val events: StateFlow<List<EventLogEntity>> = eventLog
        .observeNewest(ContractLimits.ACTIVITY_EVENTS_KEPT)
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(STOP_TIMEOUT_MILLIS), emptyList())

    private companion object {
        const val STOP_TIMEOUT_MILLIS = 5_000L
    }
}
