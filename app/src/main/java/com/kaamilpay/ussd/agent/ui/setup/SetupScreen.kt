package com.kaamilpay.ussd.agent.ui.setup

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.core.net.toUri
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.kaamilpay.ussd.agent.R
import com.kaamilpay.ussd.agent.service.Readiness
import com.kaamilpay.ussd.agent.ui.theme.AgentColors

/** One row per permission or setting; each opens the system screen that fixes it (Pu7-D-13). */
@Composable
fun SetupScreen(viewModel: SetupViewModel) {
    val readiness by viewModel.readiness.collectAsStateWithLifecycle()
    val context = LocalContext.current
    val askPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
        viewModel.refresh()
    }

    Column(
        modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(stringResource(R.string.setup_title), style = MaterialTheme.typography.headlineSmall)
        Text(stringResource(R.string.setup_hint), style = MaterialTheme.typography.bodyMedium)
        SetupRows(readiness, context) { permission -> askPermission.launch(permission) }
    }
}

@Composable
private fun SetupRows(readiness: Readiness, context: Context, askPermission: (String) -> Unit) {
    if (readiness.needsSms) {
        SetupRow(R.string.setup_sms, R.string.setup_sms_detail, readiness.hasSmsPermission, R.string.setup_grant) {
            askPermission(Manifest.permission.RECEIVE_SMS)
        }
    }
    if (readiness.needsUssd) {
        SetupRow(R.string.setup_call, R.string.setup_call_detail, readiness.hasCallPermission, R.string.setup_grant) {
            askPermission(Manifest.permission.CALL_PHONE)
        }
        SetupRow(R.string.setup_accessibility, R.string.setup_accessibility_detail, readiness.isAccessibilityEnabled, R.string.setup_open) {
            context.startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
        }
    }
    if (readiness.needsNotificationPermission && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
        SetupRow(R.string.setup_notifications, R.string.setup_notifications_detail, readiness.hasNotificationPermission, R.string.setup_grant) {
            askPermission(Manifest.permission.POST_NOTIFICATIONS)
        }
    }
    SetupRow(R.string.setup_battery, R.string.setup_battery_detail, readiness.isBatteryOptimisationIgnored, R.string.setup_open) {
        requestBatteryExemption(context)
    }
    SetupRow(R.string.setup_sim, R.string.setup_sim_detail, isDone = null, actionRes = R.string.setup_open) {
        context.startActivity(Intent(Settings.ACTION_SETTINGS))
    }
}

/** A company phone that must run day and night: the exemption is the point of the app (README, AC-23). */
@SuppressLint("BatteryLife")
private fun requestBatteryExemption(context: Context) {
    val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, ("package:" + context.packageName).toUri())
    context.startActivity(intent)
}

/** [isDone] null = a hint only (green or red cannot be checked by the app). */
@Composable
private fun SetupRow(titleRes: Int, detailRes: Int, isDone: Boolean?, actionRes: Int, onAction: () -> Unit) {
    val container = when (isDone) {
        true -> AgentColors.SuccessSoft
        false -> AgentColors.DangerSoft
        null -> AgentColors.NavySoft
    }
    Card(colors = CardDefaults.cardColors(containerColor = container), modifier = Modifier.fillMaxWidth()) {
        Row(modifier = Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(stringResource(titleRes), style = MaterialTheme.typography.titleMedium)
                Text(stringResource(detailRes), style = MaterialTheme.typography.bodyMedium)
            }
            if (isDone == true) {
                Text(stringResource(R.string.setup_done), color = AgentColors.Success, style = MaterialTheme.typography.labelLarge)
            } else {
                OutlinedButton(onClick = onAction) { Text(stringResource(actionRes)) }
            }
        }
    }
}
