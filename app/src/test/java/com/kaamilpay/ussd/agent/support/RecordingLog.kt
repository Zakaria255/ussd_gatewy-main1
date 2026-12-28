package com.kaamilpay.ussd.agent.support

import com.kaamilpay.ussd.agent.log.AgentLog
import java.util.Collections

/** Replaces the logcat sink of [AgentLog] for one test and keeps every line. */
class RecordingLog : AgentLog.Sink {
    val lines: MutableList<String> = Collections.synchronizedList(mutableListOf())

    override fun write(level: AgentLog.Level, tag: String, message: String) {
        lines.add("$level $tag $message")
    }

    fun install(): RecordingLog {
        AgentLog.sink = this
        return this
    }
}
