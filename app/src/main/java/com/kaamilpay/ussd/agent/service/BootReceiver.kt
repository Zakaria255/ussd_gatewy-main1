package com.kaamilpay.ussd.agent.service

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.kaamilpay.ussd.agent.AgentApplication
import com.kaamilpay.ussd.agent.log.AgentLog

/**
 * Starts the agent service after a reboot or an app update when the phone is signed in (Pu7-D-5). Not exported:
 * both broadcasts come from the system.
 */
class BootReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action
        if (action != Intent.ACTION_BOOT_COMPLETED && action != Intent.ACTION_MY_PACKAGE_REPLACED) {
            return
        }
        val graph = (context.applicationContext as AgentApplication).graph
        if (!graph.sessionManager.isSignedIn) {
            return
        }
        AgentLog.info(TAG, "Starting the agent after $action")
        AgentService.start(context)
    }

    private companion object {
        const val TAG = "BootReceiver"
    }
}
