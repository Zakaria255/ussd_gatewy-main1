package com.kaamilpay.ussd.agent.ui.about

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.kaamilpay.ussd.agent.R
import com.kaamilpay.ussd.agent.config.BuildSettings
import com.kaamilpay.ussd.agent.ui.theme.AgentColors

/** App version (operators compare it per phone in the portal), gateway address and the start of the install id. */
@Composable
fun AboutScreen(installId: String) {
    Column(modifier = Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        AboutLine(stringResource(R.string.about_version), BuildSettings.appVersion)
        AboutLine(stringResource(R.string.about_gateway), BuildSettings.gatewayBaseUrl)
        AboutLine(stringResource(R.string.about_install_id), installId.take(INSTALL_ID_SHOWN) + "…")
        Text(stringResource(R.string.about_note), style = MaterialTheme.typography.bodyMedium, color = AgentColors.Ink2)
    }
}

@Composable
private fun AboutLine(label: String, value: String) {
    Column {
        Text(label, style = MaterialTheme.typography.labelMedium, color = AgentColors.Ink3)
        Text(value, style = MaterialTheme.typography.bodyLarge)
    }
}

private const val INSTALL_ID_SHOWN = 8
