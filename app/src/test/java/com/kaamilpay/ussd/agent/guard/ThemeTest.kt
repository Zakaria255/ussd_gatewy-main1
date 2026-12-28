package com.kaamilpay.ussd.agent.guard

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import java.io.File

/**
 * AC-16 (Pu7-D-16): no colour of the theme — the Compose theme files and the window/icon colours in `res/values` —
 * has a hue between 40° and 70° (yellow, amber, gold, mustard) with a saturation above 20 %.
 */
class ThemeTest {

    private val hexColour = Regex("""(?:0x[Ff]{2}|#)([0-9A-Fa-f]{6})\b""")

    @Test
    fun `no yellow in the theme`() {
        val files = SourceFiles.kotlinFilesUnder(SourceFiles.theme) + File("src/main/res/values/colors.xml")
        val colours = files.flatMap { file -> hexColour.findAll(file.readText()).map { file.name to it.groupValues[1] } }
        assertTrue(colours.size >= 15, "the guard must see the palette, found ${colours.size}")

        val yellow = colours.filter { (_, hex) -> isYellow(hex) }

        assertEquals(emptyList<Pair<String, String>>(), yellow)
    }

    @Test
    fun `the guard itself recognises yellow and lets the orange warning pass`() {
        assertTrue(isYellow("FFC107"), "amber")
        assertTrue(isYellow("FFD700"), "gold")
        assertTrue(isYellow("EAB308"), "yellow-500")
        assertTrue(!isYellow("C2410C"), "the burnt-orange warning token")
        assertTrue(!isYellow("F5F7FB"), "near-white surface")
    }

    private fun isYellow(hex: String): Boolean {
        val (hue, saturation) = hueAndSaturation(hex)
        return hue in 40.0..70.0 && saturation > 0.20
    }

    /** HSL hue in degrees and saturation 0…1. */
    private fun hueAndSaturation(hex: String): Pair<Double, Double> {
        val red = hex.substring(0, 2).toInt(16) / 255.0
        val green = hex.substring(2, 4).toInt(16) / 255.0
        val blue = hex.substring(4, 6).toInt(16) / 255.0
        val max = maxOf(red, green, blue)
        val min = minOf(red, green, blue)
        val delta = max - min
        if (delta == 0.0) {
            return 0.0 to 0.0
        }
        val lightness = (max + min) / 2
        val saturation = delta / (1 - kotlin.math.abs(2 * lightness - 1))
        val hue = when (max) {
            red -> 60 * (((green - blue) / delta).mod(6.0))
            green -> 60 * ((blue - red) / delta + 2)
            else -> 60 * ((red - green) / delta + 4)
        }
        return hue to saturation
    }
}
