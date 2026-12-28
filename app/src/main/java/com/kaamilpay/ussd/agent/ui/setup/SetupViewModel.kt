package com.kaamilpay.ussd.agent.ui.setup

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.kaamilpay.ussd.agent.config.DeviceSettingsStore
import com.kaamilpay.ussd.agent.service.Readiness
import com.kaamilpay.ussd.agent.service.ReadinessChecker
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/**
 * The set-up checklist (Pu7-D-13). Which rows are needed depends on the profile, so a (re)loaded profile re-checks;
 * permissions and settings change outside the app, so the app also calls [refresh] whenever it comes to the front.
 */
class SetupViewModel(
    private val checker: ReadinessChecker,
    settings: DeviceSettingsStore,
) : ViewModel() {

    private val mutableReadiness = MutableStateFlow(checker.check())
    val readiness: StateFlow<Readiness> = mutableReadiness.asStateFlow()

    init {
        viewModelScope.launch {
            settings.profile.collect { refresh() }
        }
    }

    fun refresh() {
        mutableReadiness.value = checker.check()
    }
}
