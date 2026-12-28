package com.kaamilpay.ussd.agent.ui.activity

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.kaamilpay.ussd.agent.R
import com.kaamilpay.ussd.agent.data.EventLogEntity
import com.kaamilpay.ussd.agent.ui.theme.AgentColors
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

private val TIME_FORMAT: DateTimeFormatter = DateTimeFormatter.ofPattern("dd MMM HH:mm:ss").withZone(ZoneId.systemDefault())

/** Time, kind and a short result per line; the lines hold no PIN, no SMS text, no customer name. */
@Composable
fun ActivityScreen(viewModel: ActivityViewModel) {
    val events by viewModel.events.collectAsStateWithLifecycle()
    if (events.isEmpty()) {
        Text(stringResource(R.string.activity_empty), modifier = Modifier.padding(16.dp))
        return
    }
    LazyColumn(modifier = Modifier.fillMaxSize().padding(horizontal = 16.dp)) {
        items(events, key = { it.id }) { event -> EventLine(event) }
    }
}

@Composable
private fun EventLine(event: EventLogEntity) {
    Column(modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(
            "${TIME_FORMAT.format(Instant.ofEpochMilli(event.occurredAtMillis))}  ${event.kind}",
            style = MaterialTheme.typography.labelMedium,
            color = AgentColors.Ink3,
        )
        Text(event.summary, style = MaterialTheme.typography.bodyMedium)
    }
    HorizontalDivider(color = AgentColors.Line)
}
