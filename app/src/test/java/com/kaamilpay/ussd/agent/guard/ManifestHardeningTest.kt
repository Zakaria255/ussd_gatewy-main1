package com.kaamilpay.ussd.agent.guard

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.w3c.dom.Document
import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * AC-17 (Pu7-D-15, S-13.4): no backup, no clear text outside the debug overlay, `FLAG_SECURE` on the activity, and
 * exactly three exported components — in the source manifest and, when a build made one, in the merged manifest
 * (libraries add components too).
 */
class ManifestHardeningTest {

    private val androidNs = "http://schemas.android.com/apk/res/android"

    private val allowedExported = setOf(
        "com.kaamilpay.ussd.agent.ui.MainActivity",
        "com.kaamilpay.ussd.agent.sms.SmsReceiver",
        "com.kaamilpay.ussd.agent.ussd.UssdAccessibilityService",
    )

    @Test
    fun `backup is off and nothing is extracted`() {
        val application = application(parse(SourceFiles.mainManifest))

        assertEquals("false", application.getAttributeNS(androidNs, "allowBackup"))
        assertEquals("false", application.getAttributeNS(androidNs, "fullBackupContent"))
        assertEquals("@xml/data_extraction_rules", application.getAttributeNS(androidNs, "dataExtractionRules"))
    }

    @Test
    fun `clear text is refused outside the debug overlay`() {
        val application = application(parse(SourceFiles.mainManifest))
        assertEquals("false", application.getAttributeNS(androidNs, "usesCleartextTraffic"))
        assertEquals("@xml/network_security_config", application.getAttributeNS(androidNs, "networkSecurityConfig"))

        val mainConfig = parse(SourceFiles.mainNetworkConfig).getElementsByTagName("base-config").item(0) as Element
        assertEquals("false", mainConfig.getAttribute("cleartextTrafficPermitted"))
        assertTrue(SourceFiles.debugNetworkConfig.isFile, "clear text is allowed by the debug overlay only")
        assertTrue(!File("src/release").exists(), "no release overlay may loosen the main config")
    }

    @Test
    fun `exactly the three allowed components are exported, each behind its system permission`() {
        val document = parse(SourceFiles.mainManifest)

        assertEquals(allowedExported, exportedComponents(document, "com.kaamilpay.ussd.agent"))
        assertEquals("android.permission.BROADCAST_SMS", component(document, ".sms.SmsReceiver").getAttributeNS(androidNs, "permission"))
        assertEquals(
            "android.permission.BIND_ACCESSIBILITY_SERVICE",
            component(document, ".ussd.UssdAccessibilityService").getAttributeNS(androidNs, "permission"),
        )
    }

    @Test
    fun `the merged manifest of the last debug build exports the same three components`() {
        val merged = File("build/intermediates/merged_manifest/debug")
            .takeIf { it.isDirectory }
            ?.walkTopDown()
            ?.firstOrNull { it.name == "AndroidManifest.xml" }
            ?: return
        val document = parse(merged)

        assertEquals(allowedExported, exportedComponents(document, "com.kaamilpay.ussd.agent"))
        assertEquals("false", application(document).getAttributeNS(androidNs, "allowBackup"))
    }

    @Test
    fun `the activity sets FLAG_SECURE`() {
        val activity = File(SourceFiles.mainKotlin, "ui/MainActivity.kt").readText()

        assertTrue(activity.contains("WindowManager.LayoutParams.FLAG_SECURE"))
    }

    private fun exportedComponents(document: Document, packageName: String): Set<String> {
        val exported = mutableSetOf<String>()
        for (tag in listOf("activity", "activity-alias", "service", "receiver", "provider")) {
            val nodes = document.getElementsByTagName(tag)
            for (index in 0 until nodes.length) {
                val element = nodes.item(index) as Element
                if (element.getAttributeNS(androidNs, "exported") == "true") {
                    exported.add(fullName(element.getAttributeNS(androidNs, "name"), packageName))
                }
            }
        }
        return exported
    }

    private fun component(document: Document, name: String): Element {
        for (tag in listOf("activity", "service", "receiver")) {
            val nodes = document.getElementsByTagName(tag)
            for (index in 0 until nodes.length) {
                val element = nodes.item(index) as Element
                if (element.getAttributeNS(androidNs, "name") == name) {
                    return element
                }
            }
        }
        error("No component $name in the manifest")
    }

    private fun fullName(name: String, packageName: String) = if (name.startsWith(".")) packageName + name else name

    private fun application(document: Document) = document.getElementsByTagName("application").item(0) as Element

    private fun parse(file: File): Document {
        val factory = DocumentBuilderFactory.newInstance()
        factory.isNamespaceAware = true
        return factory.newDocumentBuilder().parse(file)
    }
}
