package com.kaamilpay.ussd.agent.support

import com.kaamilpay.ussd.agent.service.AgentLoops
import com.kaamilpay.ussd.agent.service.AgentStateStore
import com.kaamilpay.ussd.agent.service.DeviceStatus
import com.kaamilpay.ussd.agent.service.HeartbeatLoop
import com.kaamilpay.ussd.agent.service.ProfileLoader
import com.kaamilpay.ussd.agent.sms.SmsOutbox
import com.kaamilpay.ussd.agent.sms.SmsOutboxSender
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.test.TestScope

/** The service loops wired as `AgentGraph` wires them, on top of a [JobRig] (same fake gateway and driver). */
class ServiceRig(scope: TestScope) {
    val jobs = JobRig(scope)
    val gateway = jobs.gateway
    val settings = jobs.settings
    val outboxDao = InMemorySmsOutboxDao()
    val outbox = SmsOutbox(outboxDao, jobs.clock)
    val state = AgentStateStore()
    var smsPermission = true
    var battery: Int? = 80

    val status = DeviceStatus(settings, jobs.driver, jobs.coordinator, outbox, { smsPermission }, { battery })
    val profileLoader = ProfileLoader(gateway, settings)
    val heartbeat = HeartbeatLoop(gateway, settings, status, profileLoader, state, jobs.clock, "1.0.0-test")
    val smsSender = SmsOutboxSender(outbox, gateway, settings, { _, _ -> }, Channel(Channel.CONFLATED))
    val loops = AgentLoops(settings, profileLoader, heartbeat, smsSender, jobs.loop)
}
