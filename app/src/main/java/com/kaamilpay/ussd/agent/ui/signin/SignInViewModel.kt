package com.kaamilpay.ussd.agent.ui.signin

import androidx.annotation.StringRes
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.kaamilpay.ussd.agent.R
import com.kaamilpay.ussd.agent.api.GatewayErrorCodes
import com.kaamilpay.ussd.agent.auth.SessionManager
import com.kaamilpay.ussd.agent.auth.SignInResult
import com.kaamilpay.ussd.agent.auth.SignOutReason
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** What the sign-in screen shows: a message as a string resource plus an optional detail (a gateway code). */
data class SignInUiState(
    val isWorking: Boolean = false,
    @param:StringRes val messageRes: Int? = null,
    val messageDetail: String? = null,
)

/**
 * U-AUTH.01 from the sign-in screen (Pu7-D-4). The password arrives as a `CharArray` that [SessionManager] wipes;
 * nothing of it is kept here. After a sign-in the agent service is started.
 */
class SignInViewModel(
    private val sessionManager: SessionManager,
    signOutReason: SignOutReason?,
    private val startAgent: () -> Unit,
) : ViewModel() {

    private val mutableState = MutableStateFlow(SignInUiState(messageRes = messageFor(signOutReason)))
    val state: StateFlow<SignInUiState> = mutableState.asStateFlow()

    fun signIn(username: String, password: CharArray) {
        if (mutableState.value.isWorking) {
            password.fill('\u0000')
            return
        }
        mutableState.value = SignInUiState(isWorking = true)
        viewModelScope.launch {
            val result = withContext(Dispatchers.IO) { sessionManager.signIn(username, password) }
            if (result is SignInResult.Success) {
                startAgent()
            }
            mutableState.update { stateFor(result) }
        }
    }

    private fun stateFor(result: SignInResult): SignInUiState = when (result) {
        SignInResult.Success -> SignInUiState()
        is SignInResult.Refused -> refusedState(result)
    }

    private fun refusedState(result: SignInResult.Refused): SignInUiState {
        val known = when (result.code) {
            null -> R.string.sign_in_no_connection
            GatewayErrorCodes.WRONG_CREDENTIALS -> R.string.sign_in_wrong_credentials
            GatewayErrorCodes.LOCKED -> R.string.sign_in_locked
            GatewayErrorCodes.BOUND_TO_ANOTHER_PHONE -> R.string.sign_in_bound
            GatewayErrorCodes.ACCOUNT_DISABLED -> R.string.sign_in_disabled
            SessionManager.NOT_A_DEVICE_LOGIN -> R.string.sign_in_not_device
            else -> null
        }
        if (known != null) {
            return SignInUiState(messageRes = known)
        }
        return SignInUiState(messageRes = R.string.sign_in_refused, messageDetail = result.code)
    }

    private fun messageFor(reason: SignOutReason?): Int? = when (reason) {
        SignOutReason.SESSION_ENDED -> R.string.signed_out_session_ended
        SignOutReason.ACCOUNT_DISABLED -> R.string.signed_out_disabled
        SignOutReason.BOUND_TO_ANOTHER_PHONE -> R.string.signed_out_bound
        SignOutReason.USER_SIGNED_OUT, null -> null
    }
}
