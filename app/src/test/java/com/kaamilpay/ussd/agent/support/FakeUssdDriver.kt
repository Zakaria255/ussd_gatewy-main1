package com.kaamilpay.ussd.agent.support

import com.kaamilpay.ussd.agent.ussd.InputResult
import com.kaamilpay.ussd.agent.ussd.ScreenRead
import com.kaamilpay.ussd.agent.ussd.UssdDriver
import kotlinx.coroutines.delay
import java.util.Collections
import java.util.concurrent.atomic.AtomicInteger
import kotlin.time.Duration

/**
 * A scripted USSD dialog. `screens` answers the reads in order (a missing answer is a timeout); every call is in
 * [calls] (`"dial *712#"`, `"send 2"`, `"read"`, `"cancel"`). [maxOpenSessions] proves one session at a time.
 */
class FakeUssdDriver(vararg screens: ScreenRead) : UssdDriver {

    val calls: MutableList<String> = Collections.synchronizedList(mutableListOf())
    private val answers = ArrayDeque(screens.toList())
    private val openSessions = AtomicInteger()

    var ready = true
    var dialWorks = true
    var inputResult = InputResult.SENT

    /** Virtual time a read takes, so parallel jobs overlap in a test unless the mutex keeps them apart. */
    var readTakes: Duration = Duration.ZERO

    @Volatile
    var maxOpenSessions = 0
        private set

    fun screen(text: String) = ScreenRead.Screen(text)

    override fun isReady(): Boolean = ready

    override suspend fun dial(code: String): Boolean {
        calls.add("dial $code")
        if (!dialWorks) {
            return false
        }
        val open = openSessions.incrementAndGet()
        maxOpenSessions = maxOf(maxOpenSessions, open)
        return true
    }

    override suspend fun sendInput(text: String): InputResult {
        calls.add("send $text")
        return inputResult
    }

    override suspend fun readScreen(timeout: Duration): ScreenRead {
        calls.add("read")
        if (readTakes > Duration.ZERO) {
            delay(readTakes)
        }
        return synchronized(answers) { answers.removeFirstOrNull() } ?: ScreenRead.NoScreen
    }

    override suspend fun cancel() {
        calls.add("cancel")
        if (openSessions.get() > 0) {
            openSessions.decrementAndGet()
        }
    }

    fun driverCallsOtherThanCancel(): List<String> = calls.filter { it != "cancel" }
}
