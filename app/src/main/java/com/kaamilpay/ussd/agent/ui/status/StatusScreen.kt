package com.kaamilpay.ussd.agent.ui.status

import android.text.format.DateUtils
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.kaamilpay.ussd.agent.R
import com.kaamilpay.ussd.agent.ui.theme.AgentColors

/** What a supervisor reads at a glance (Pu7-D-14): who, online or not, outbox, current job, two switches. */
@Composable
fun StatusScreen(viewModel: StatusViewModel) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    var confirmSignOut by remember { mutableStateOf(false) }

    Column(
        modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        OnlineBanner(state)
        InfoCard {
            InfoLine(stringResource(R.string.status_device), "${state.deviceCode.orEmpty()}  ${state.deviceName.orEmpty()}")
            InfoLine(stringResource(R.string.status_client), state.clientCode.orEmpty())
            InfoLine(stringResource(R.string.status_capabilities), capabilitiesText(state))
            state.ussdPhoneEnding?.let { InfoLine(stringResource(R.string.status_ussd_phone), it) }
        }
        InfoCard {
            InfoLine(stringResource(R.string.status_outbox), state.outboxCount.toString())
            InfoLine(stringResource(R.string.status_current_job), currentJobText(state))
        }
        InfoCard {
            SwitchLine(stringResource(R.string.status_pause_jobs), !state.jobsPaused, viewModel::setJobsRunning)
            SwitchLine(stringResource(R.string.status_pause_sms), !state.smsPaused, viewModel::setSmsForwarding)
        }
        OutlinedButton(onClick = { confirmSignOut = true }, modifier = Modifier.fillMaxWidth()) {
            Text(stringResource(R.string.status_sign_out))
        }
    }
    if (confirmSignOut) {
        SignOutDialog(state.outboxCount, onConfirm = viewModel::signOut, onDismiss = { confirmSignOut = false })
    }
}

@Composable
private fun OnlineBanner(state: StatusUiState) {
    val container = if (state.isOnline) AgentColors.SuccessSoft else AgentColors.WarningSoft
    val accent = if (state.isOnline) AgentColors.Success else AgentColors.Warning
    val title = stringResource(if (state.isOnline) R.string.status_online else R.string.status_offline)
    val heartbeat = state.lastHeartbeatAtMillis
        ?.let { DateUtils.getRelativeTimeSpanString(it).toString() }
        ?: stringResource(R.string.status_never)
    Card(colors = CardDefaults.cardColors(containerColor = container), modifier = Modifier.fillMaxWidth()) {
        Column(modifier = Modifier.padding(16.dp)) {
            Text(title, color = accent, style = MaterialTheme.typography.headlineSmall)
            Text(stringResource(R.string.status_last_heartbeat, heartbeat), style = MaterialTheme.typography.bodyMedium)
        }
    }
}

@Composable
private fun capabilitiesText(state: StatusUiState): String {
    val parts = mutableListOf<String>()
    if (state.canPayout) {
        parts.add(stringResource(R.string.status_capability_payout))
    }
    if (state.canNameCheck) {
        parts.add(stringResource(R.string.status_capability_name_check))
    }
    for (provider in state.smsProviders) {
        parts.add(stringResource(R.string.status_capability_sms, provider))
    }
    if (parts.isEmpty()) {
        return stringResource(R.string.status_capability_none)
    }
    return parts.joinToString(", ")
}

@Composable
private fun currentJobText(state: StatusUiState): String {
    val job = state.currentJob ?: return stringResource(R.string.status_no_job)
    return stringResource(R.string.status_job_line, job.type, job.reference, job.stepNumber, job.stepCount)
}

@Composable
private fun InfoCard(content: @Composable () -> Unit) {
    Card(modifier = Modifier.fillMaxWidth()) {
        Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) { content() }
    }
}

@Composable
private fun InfoLine(label: String, value: String) {
    Row(modifier = Modifier.fillMaxWidth()) {
        Text(label, style = MaterialTheme.typography.bodyMedium, color = AgentColors.Ink2, modifier = Modifier.weight(1f))
        Text(value, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1.4f))
    }
}

@Composable
private fun SwitchLine(label: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(label, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
        Switch(checked = checked, onCheckedChange = onChange)
    }
}

@Composable
private fun SignOutDialog(outboxCount: Int, onConfirm: () -> Unit, onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.sign_out_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(stringResource(R.string.sign_out_message))
                if (outboxCount > 0) {
                    Text(stringResource(R.string.sign_out_outbox_warning, outboxCount), color = AgentColors.Warning)
                }
            }
        },
        confirmButton = {
            TextButton(onClick = {
                onDismiss()
                onConfirm()
            }) { Text(stringResource(R.string.sign_out_confirm)) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
    )
}
