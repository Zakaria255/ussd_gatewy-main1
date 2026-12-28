package com.kaamilpay.ussd.agent.log

import android.util.Log
import com.kaamilpay.ussd.agent.config.BuildSettings

/**
 * The only door to the system log (Pu7-D-15, AC-17). It takes a tag and a finished sentence: never a `Job`, a token,
 * a PIN or an SMS text. Callers build their sentence from codes, counts and references only. `debug` lines are
 * dropped in release builds. Tests replace [sink] to read what was logged (`SecretLeakTest`).
 */
object AgentLog {

    fun interface Sink {
        fun write(level: Level, tag: String, message: String)
    }

    enum class Level { DEBUG, INFO, WARN, ERROR }

    @Volatile
    var sink: Sink = LogcatSink

    fun debug(tag: String, message: String) {
        if (!BuildSettings.isDebugBuild) {
            return
        }
        sink.write(Level.DEBUG, tag, message)
    }

    fun info(tag: String, message: String) {
        sink.write(Level.INFO, tag, message)
    }

    fun warn(tag: String, message: String) {
        sink.write(Level.WARN, tag, message)
    }

    fun error(tag: String, message: String) {
        sink.write(Level.ERROR, tag, message)
    }

    private object LogcatSink : Sink {
        override fun write(level: Level, tag: String, message: String) {
            val fullTag = TAG_PREFIX + tag
            when (level) {
                Level.DEBUG -> Log.d(fullTag, message)
                Level.INFO -> Log.i(fullTag, message)
                Level.WARN -> Log.w(fullTag, message)
                Level.ERROR -> Log.e(fullTag, message)
            }
        }
    }

    private const val TAG_PREFIX = "KpAgent."
}
