package com.kaamilpay.ussd.agent.guard

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

/** AC-17 (Pu7-D-15): `android.util.Log`, `println` and `printStackTrace` appear nowhere outside `log/AgentLog.kt`. */
class NoDirectLogTest {

    private val forbidden = listOf(
        Regex("""\bandroid\.util\.Log\b"""),
        Regex("""(?<![A-Za-z.])Log\.(v|d|i|w|e|wtf)\("""),
        Regex("""\bprintln\("""),
        Regex("""\.printStackTrace\("""),
    )

    @Test
    fun `no direct logging outside AgentLog`() {
        val offenders = mutableListOf<String>()
        for (file in SourceFiles.kotlinFilesUnder(SourceFiles.mainKotlin)) {
            if (file.name == "AgentLog.kt") {
                continue
            }
            for ((number, line) in SourceFiles.codeLines(file)) {
                if (forbidden.any { it.containsMatchIn(line) }) {
                    offenders.add("${file.name}:$number $line")
                }
            }
        }
        assertEquals(emptyList<String>(), offenders)
    }

    @Test
    fun `the guard itself recognises a direct log call`() {
        assertTrue(forbidden.any { it.containsMatchIn("""        Log.d(TAG, "x")""") })
        assertTrue(forbidden.none { it.containsMatchIn("""        AgentLog.info(TAG, "x")""") })
    }
}
