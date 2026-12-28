package com.kaamilpay.ussd.agent.service

import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleService
import androidx.lifecycle.lifecycleScope
import com.kaamilpay.ussd.agent.AgentApplication
import com.kaamilpay.ussd.agent.auth.SessionState
import com.kaamilpay.ussd.agent.log.AgentLog
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

/**
 * The one foreground service (Pu7-D-5): owns the heartbeat, SMS and job loops ([AgentLoops]) while the phone is
 * signed in. Started after sign-in, after boot and after an app update; restarted by Android (`START_STICKY`), and
 * every start runs the never-resume rule first (`StartupRecovery`). Stops itself when the session ends.
 */
class AgentService : LifecycleService() {

    private val graph
        get() = (application as AgentApplication).graph

    override fun onCreate() {
        super.onCreate()
        AgentNotification.createChannel(this)
        startInForeground()
        graph.agentState.markServiceRunning(true)
        stopWhenSignedOut()
        keepNotificationCurrent()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        super.onStartCommand(intent, flags, startId)
        if (!graph.sessionManager.isSignedIn) {
            stopSelf()
            return START_NOT_STICKY
        }
        graph.loops.start(CoroutineScope(lifecycleScope.coroutineContext + Dispatchers.IO))
        return START_STICKY
    }

    override fun onDestroy() {
        graph.loops.stop()
        graph.agentState.markServiceRunning(false)
        AgentLog.info(TAG, "Agent service stopped")
        super.onDestroy()
    }

    private fun startInForeground() {
        val notification = AgentNotification.build(this, graph.agentState.state.value)
        ServiceCompat.startForeground(this, AgentNotification.NOTIFICATION_ID, notification, foregroundType())
    }

    private fun stopWhenSignedOut() {
        lifecycleScope.launch {
            graph.sessionManager.state.collect { session ->
                if (session is SessionState.SignedOut) {
                    graph.loops.stop()
                    stopSelf()
                }
            }
        }
    }

    private fun keepNotificationCurrent() {
        lifecycleScope.launch {
            graph.agentState.state.collect { state -> AgentNotification.update(this@AgentService, state) }
        }
    }

    companion object {
        private const val TAG = "AgentService"

        fun start(context: Context) {
            ContextCompat.startForegroundService(context, Intent(context, AgentService::class.java))
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, AgentService::class.java))
        }

        /**
         * `specialUse` from Android 14: a `dataSync` service is stopped after 6 hours a day on Android 15 and may not
         * be started from `BOOT_COMPLETED` there; the cashier phone runs day and night. `dataSync` before that.
         */
        private fun foregroundType(): Int = when {
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE -> ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q -> ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
            else -> 0
        }
    }
}
