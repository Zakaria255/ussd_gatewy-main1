package com.kaamilpay.ussd.agent.ui

import android.os.Bundle
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import com.kaamilpay.ussd.agent.AgentApplication
import com.kaamilpay.ussd.agent.service.AgentService

/**
 * The single activity (Pu7-D-1). `FLAG_SECURE`: no screenshots and no preview in the recent apps (S-13.4). Opening the
 * app while signed in makes sure the agent service runs.
 */
class MainActivity : ComponentActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.setFlags(WindowManager.LayoutParams.FLAG_SECURE, WindowManager.LayoutParams.FLAG_SECURE)
        val graph = (application as AgentApplication).graph
        if (graph.sessionManager.isSignedIn) {
            AgentService.start(this)
        }
        setContent {
            AgentApp(graph) { AgentService.start(this) }
        }
    }
}
