package com.kaamilpay.ussd.agent.guard

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import java.io.File

/**
 * AC-15 (S-13.6): the job, SMS and service packages contain no literal duration. Intervals, timeouts and batch sizes
 * come from the device profile; the few fixed back-off rules live in `config/LocalTimings`.
 */
class NoMagicTimingTest {

    private val literalDurations = listOf(
        Regex("""\b\d[\d_]*L?\s*\.\s*(milliseconds|seconds|minutes|hours|days)\b"""),
        Regex("""\b(delay|withTimeout|withTimeoutOrNull|sleep)\(\s*\d"""),
        Regex("""Duration\.of(Millis|Seconds|Minutes|Hours)\(\s*\d"""),
        Regex("""\*\s*1_?000L?\b|\b1_?000L?\s*\*"""),
        Regex("""TimeUnit\.(MILLISECONDS|SECONDS|MINUTES)"""),
    )

    private val packages = listOf("job", "sms", "service").map { File(SourceFiles.mainKotlin, it) }

    @Test
    fun `no literal durations in the job, sms and service packages`() {
        val offenders = mutableListOf<String>()
        for (folder in packages) {
            for (file in SourceFiles.kotlinFilesUnder(folder)) {
                offenders.addAll(literalDurationLines(file))
            }
        }
        assertEquals(emptyList<String>(), offenders)
    }

    @Test
    fun `the guard itself recognises a literal duration`() {
        assertTrue(isLiteralDuration("        delay(5_000)"))
        assertTrue(isLiteralDuration("        val wait = 30.seconds"))
        assertTrue(isLiteralDuration("        val wait = seconds * 1000"))
        assertFalse(isLiteralDuration("        delay(backoff.next())"))
        assertFalse(isLiteralDuration("        delay(claimPollSeconds.coerceAtLeast(1).seconds)"))
    }

    private fun literalDurationLines(file: File): List<String> = SourceFiles.codeLines(file)
        .filter { (_, line) -> isLiteralDuration(line) }
        .map { (number, line) -> "${file.name}:$number ${line.trim()}" }

    private fun isLiteralDuration(line: String): Boolean = literalDurations.any { it.containsMatchIn(line) }
}
