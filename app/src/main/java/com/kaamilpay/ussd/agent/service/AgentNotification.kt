package com.kaamilpay.ussd.agent.service

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationCompat
import com.kaamilpay.ussd.agent.R
import com.kaamilpay.ussd.agent.ui.MainActivity

/**
 * The ongoing notification of the foreground service (Pu7-D-5): "KaamilPay agent is running" and one state line
 * (online or not, the job it runs). No amount, no number, no name.
 */
object AgentNotification {
    const val NOTIFICATION_ID = 1001
    private const val CHANNEL_ID = "agent"

    fun createChannel(context: Context) {
        val channel = NotificationChannel(
            CHANNEL_ID,
            context.getString(R.string.notification_channel_name),
            NotificationManager.IMPORTANCE_LOW,
        )
        context.getSystemService(NotificationManager::class.java)?.createNotificationChannel(channel)
    }

    fun build(context: Context, state: AgentState): Notification {
        val openApp = PendingIntent.getActivity(
            context,
            0,
            Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        return NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(context.getString(R.string.notification_title))
            .setContentText(stateLine(context, state))
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(openApp)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()
    }

    fun update(context: Context, state: AgentState) {
        context.getSystemService(NotificationManager::class.java)?.notify(NOTIFICATION_ID, build(context, state))
    }

    private fun stateLine(context: Context, state: AgentState): String {
        val job = state.currentJob
        if (job != null) {
            return context.getString(R.string.notification_running_job, job.type, job.stepNumber, job.stepCount)
        }
        if (state.isOnline) {
            return context.getString(R.string.notification_online)
        }
        return context.getString(R.string.notification_offline)
    }
}
