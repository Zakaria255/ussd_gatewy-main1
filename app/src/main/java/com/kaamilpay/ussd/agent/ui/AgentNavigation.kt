package com.kaamilpay.ussd.agent.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.material3.PrimaryTabRow
import androidx.compose.material3.Surface
import androidx.compose.material3.Tab
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.kaamilpay.ussd.agent.AgentGraph
import com.kaamilpay.ussd.agent.R
import com.kaamilpay.ussd.agent.auth.SessionState
import com.kaamilpay.ussd.agent.ui.about.AboutScreen
import com.kaamilpay.ussd.agent.ui.activity.ActivityScreen
import com.kaamilpay.ussd.agent.ui.activity.ActivityViewModel
import com.kaamilpay.ussd.agent.ui.setup.SetupScreen
import com.kaamilpay.ussd.agent.ui.setup.SetupViewModel
import com.kaamilpay.ussd.agent.ui.signin.SignInScreen
import com.kaamilpay.ussd.agent.ui.signin.SignInViewModel
import com.kaamilpay.ussd.agent.ui.status.StatusScreen
import com.kaamilpay.ussd.agent.ui.status.StatusViewModel
import com.kaamilpay.ussd.agent.ui.theme.AgentTheme

/**
 * Which screen shows (Pu7-D-13, Pu7-D-14): signed out → sign-in; signed in but a checklist row is red → set-up;
 * otherwise the tabs status, activity and about.
 */
@Composable
fun AgentApp(graph: AgentGraph, startAgent: () -> Unit) {
    AgentTheme {
        Surface(modifier = Modifier.fillMaxSize().safeDrawingPadding()) {
            val session by graph.sessionManager.state.collectAsStateWithLifecycle()
            when (val current = session) {
                is SessionState.SignedOut -> SignedOutApp(graph, current, startAgent)
                is SessionState.SignedIn -> SignedInApp(graph)
            }
        }
    }
}

@Composable
private fun SignedOutApp(graph: AgentGraph, session: SessionState.SignedOut, startAgent: () -> Unit) {
    val viewModel = viewModel(key = "signIn-${session.reason}") {
        SignInViewModel(graph.sessionManager, session.reason, startAgent)
    }
    SignInScreen(viewModel)
}

@Composable
private fun SignedInApp(graph: AgentGraph) {
    val setup = viewModel { SetupViewModel(graph.readiness, graph.settings) }
    val readiness by setup.readiness.collectAsStateWithLifecycle()
    LifecycleResumeEffect(Unit) {
        setup.refresh()
        onPauseOrDispose { }
    }
    if (!readiness.isComplete) {
        SetupScreen(setup)
        return
    }
    MainTabs(graph)
}

@Composable
private fun MainTabs(graph: AgentGraph) {
    var selected by rememberSaveable { mutableIntStateOf(0) }
    val tabs = listOf(R.string.tab_status, R.string.tab_activity, R.string.tab_about)
    Column {
        PrimaryTabRow(selectedTabIndex = selected) {
            tabs.forEachIndexed { index, titleRes ->
                Tab(selected = selected == index, onClick = { selected = index }, text = { Text(stringResource(titleRes)) })
            }
        }
        when (selected) {
            0 -> StatusTab(graph)
            1 -> ActivityScreen(viewModel { ActivityViewModel(graph.database.eventLogDao()) })
            else -> AboutScreen(graph.installId.value)
        }
    }
}

@Composable
private fun StatusTab(graph: AgentGraph) {
    val viewModel = viewModel {
        StatusViewModel(graph.sessionManager, graph.settings, graph.agentState, graph.outbox.observePendingCount())
    }
    StatusScreen(viewModel)
}
