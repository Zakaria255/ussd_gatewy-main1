package com.kaamilpay.ussd.agent.guard

import java.io.File

/** The app's source files, read by the guard tests. Unit tests run with the module folder (`app/`) as working dir. */
object SourceFiles {
    val mainKotlin = File("src/main/java/com/kaamilpay/ussd/agent")
    val mainManifest = File("src/main/AndroidManifest.xml")
    val mainNetworkConfig = File("src/main/res/xml/network_security_config.xml")
    val debugNetworkConfig = File("src/debug/res/xml/network_security_config.xml")
    val theme = File("src/main/java/com/kaamilpay/ussd/agent/ui/theme")

    fun kotlinFilesUnder(folder: File): List<File> {
        check(folder.isDirectory) { "Missing folder ${folder.absolutePath}" }
        return folder.walkTopDown().filter { it.isFile && it.extension == "kt" }.toList()
    }

    /** Source lines without comments, so a KDoc that names a rule does not break the rule's guard. */
    fun codeLines(file: File): List<Pair<Int, String>> = file.readLines()
        .mapIndexed { index, line -> (index + 1) to line }
        .filterNot { (_, line) -> isComment(line) }

    private fun isComment(line: String): Boolean {
        val trimmed = line.trim()
        return trimmed.startsWith("//") || trimmed.startsWith("*") || trimmed.startsWith("/*")
    }
}
