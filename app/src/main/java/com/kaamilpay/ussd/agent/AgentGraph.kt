package com.kaamilpay.ussd.agent

import android.content.Context
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import com.kaamilpay.ussd.agent.api.GatewayApi
import com.kaamilpay.ussd.agent.api.GatewayClientFactory
import com.kaamilpay.ussd.agent.api.RetrofitDeviceGateway
import com.kaamilpay.ussd.agent.auth.EncryptedTokenStore
import com.kaamilpay.ussd.agent.auth.InstallId
import com.kaamilpay.ussd.agent.auth.SessionManager
import com.kaamilpay.ussd.agent.config.BuildSettings
import com.kaamilpay.ussd.agent.config.Clock
import com.kaamilpay.ussd.agent.config.DeviceSettingsStore
import com.kaamilpay.ussd.agent.config.SharedPreferencesKeyValueStore
import com.kaamilpay.ussd.agent.data.AgentDatabase
import com.kaamilpay.ussd.agent.data.RoomEventRecorder
import com.kaamilpay.ussd.agent.job.JobAborter
import com.kaamilpay.ussd.agent.job.JobLoop
import com.kaamilpay.ussd.agent.job.JobRunner
import com.kaamilpay.ussd.agent.job.StartupRecovery
import com.kaamilpay.ussd.agent.job.StepExecutor
import com.kaamilpay.ussd.agent.job.StepReporter
import com.kaamilpay.ussd.agent.job.UssdSession
import com.kaamilpay.ussd.agent.service.AgentLoops
import com.kaamilpay.ussd.agent.service.AgentStateStore
import com.kaamilpay.ussd.agent.service.DeviceStatus
import com.kaamilpay.ussd.agent.service.HeartbeatLoop
import com.kaamilpay.ussd.agent.service.ProfileLoader
import com.kaamilpay.ussd.agent.service.ReadinessChecker
import com.kaamilpay.ussd.agent.sms.SmsFilter
import com.kaamilpay.ussd.agent.sms.SmsIntake
import com.kaamilpay.ussd.agent.sms.SmsOutbox
import com.kaamilpay.ussd.agent.sms.SmsOutboxSender
import com.kaamilpay.ussd.agent.ussd.AccessibilityUssdDriver
import com.kaamilpay.ussd.agent.ussd.UssdCoordinator
import com.kaamilpay.ussd.agent.ussd.UssdDialer
import com.kaamilpay.ussd.agent.ussd.UssdLabels
import com.kaamilpay.ussd.agent.ussd.UssdScreenTracker
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.channels.Channel
import kotlin.time.Duration.Companion.seconds

/**
 * Every object of the agent, built once, by hand (no DI framework: the graph is small and reads top to bottom).
 * The order is the order of dependency: storage, HTTP and session, SMS, USSD, jobs, loops.
 */
class AgentGraph(context: Context) {

    private val appContext = context.applicationContext
    private val clock = Clock.SYSTEM
    private val json = GatewayClientFactory.json

    /** For receivers that must finish work after `onReceive` returned (`goAsync`). */
    val backgroundScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    // Storage: one encrypted key-value file (tokens, install id, cached profile) and the Room database.
    private val keyValueStore = SharedPreferencesKeyValueStore(openEncryptedPreferences(appContext))
    val installId = InstallId(keyValueStore)
    val tokenStore = EncryptedTokenStore(keyValueStore, json)
    val settings = DeviceSettingsStore(keyValueStore, json)
    val database = AgentDatabase.open(appContext)
    val outbox = SmsOutbox(database.smsOutboxDao(), clock)
    val recorder = RoomEventRecorder(database.eventLogDao(), clock)

    // HTTP and the device session.
    private val api: GatewayApi = GatewayClientFactory.createApi(
        baseUrl = BuildSettings.gatewayBaseUrl,
        installId = installId,
        tokenStore = tokenStore,
        sessionManager = { sessionManager },
    )
    val gateway = RetrofitDeviceGateway(api, json)
    val sessionManager: SessionManager =
        SessionManager(api, tokenStore, json, BuildSettings.appVersion) { forgetPreviousUser() }

    // SMS.
    val smsNudges = Channel<Unit>(Channel.CONFLATED)
    val smsIntake = SmsIntake(SmsFilter { settings.current }, outbox, recorder) { smsNudges.trySend(Unit) }
    private val smsSender = SmsOutboxSender(outbox, gateway, settings, recorder, smsNudges)

    // USSD.
    val screenTracker = UssdScreenTracker()
    val coordinator = UssdCoordinator()
    val driver = AccessibilityUssdDriver(UssdDialer(appContext), screenTracker)
    val readiness = ReadinessChecker(appContext, settings)

    // Jobs.
    val agentState = AgentStateStore()
    private val aborter = JobAborter(gateway, recorder)
    private val executor = StepExecutor(driver) { stepTimeoutSeconds().seconds }
    private val reporter = StepReporter(gateway, clock) { (stepTimeoutSeconds() * 2).seconds }
    private val runner = JobRunner(executor, reporter, aborter, { UssdSession(driver) }, recorder, agentState)
    private val jobLoop = JobLoop(gateway, coordinator, driver, settings, StartupRecovery(gateway, aborter), runner, aborter)

    // The loops of the foreground service.
    private val deviceStatus = DeviceStatus(
        settings, driver, coordinator, outbox, readiness::hasSmsPermission, readiness::batteryPercent,
    )
    private val profileLoader = ProfileLoader(gateway, settings)
    private val heartbeat = HeartbeatLoop(
        gateway, settings, deviceStatus, profileLoader, agentState, clock, BuildSettings.appVersion,
    )
    val loops = AgentLoops(settings, profileLoader, heartbeat, smsSender, jobLoop)

    /** The profile's button labels for the accessibility service. */
    fun ussdLabels(): UssdLabels {
        val profileSettings = settings.current?.settings ?: return UssdLabels.NONE
        return UssdLabels.of(profileSettings.ussdSendLabels, profileSettings.ussdCancelLabels)
    }

    private fun stepTimeoutSeconds(): Int = settings.current?.settings?.ussdStepTimeoutSeconds ?: 0

    /** Another device user signs in on this phone: the previous user's SMS and profile are not theirs (§6). */
    private fun forgetPreviousUser() {
        outbox.deleteAll()
        settings.clear()
    }

    private companion object {
        const val PREFERENCES_FILE = "kaamilpay-agent-secure"

        fun openEncryptedPreferences(context: Context) = EncryptedSharedPreferences.create(
            context,
            PREFERENCES_FILE,
            MasterKey.Builder(context).setKeyScheme(MasterKey.KeyScheme.AES256_GCM).build(),
            EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
            EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
        )
    }
}
