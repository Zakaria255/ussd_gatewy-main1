package com.kaamilpay.ussd.agent.api

import kotlinx.serialization.KSerializer
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.jsonObject
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Test
import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.Arguments
import org.junit.jupiter.params.provider.MethodSource

/**
 * AC-2 (Pu7-D-17): the agent's DTOs equal the gateway contract. Every U-AUTH and U-DEV response snapshot of the
 * gateway (copied from `kaamilpay-ussd-gateway/src/test/resources/contract/`) parses into its data class with unknown
 * keys **refused** (so no contract field is lost) and serialises back to exactly the snapshot's keys; every request
 * class serialises to exactly the field names of contract §5 and §7.
 */
class ContractSnapshotTest {

    /** Strict: a contract field the DTO does not know fails the test. */
    private val strictJson = Json(GatewayClientFactory.json) { ignoreUnknownKeys = false }

    @ParameterizedTest(name = "{0}")
    @MethodSource("responses")
    fun `response snapshot parses into the DTO and back to the same keys`(id: String, serializer: KSerializer<*>) {
        val shape = SnapshotExamples.readSnapshot(id)
        val filled = SnapshotExamples.example(shape, fillNullable = true)

        val decoded = strictJson.decodeFromJsonElement(serializer, filled)
        val encoded = encode(serializer, decoded)

        assertEquals(SnapshotExamples.keyPaths(filled), SnapshotExamples.keyPaths(encoded), id)
    }

    @ParameterizedTest(name = "{0} with nulls")
    @MethodSource("responses")
    fun `response snapshot with every nullable value null still parses`(id: String, serializer: KSerializer<*>) {
        val shape = SnapshotExamples.readSnapshot(id)
        val withNulls = SnapshotExamples.example(shape, fillNullable = false)

        strictJson.decodeFromJsonElement(serializer, withNulls)
    }

    @Test
    fun `U-AUTH-03 answers data null`() {
        val shape = SnapshotExamples.readSnapshot("U-AUTH.03")
        assertEquals(JsonNull, SnapshotExamples.example(shape, fillNullable = true))
        val envelope = """{"traceId":"t","status":{"code":"OK","message":"OK"},"data":null}"""
        val decoded = strictJson.decodeFromString<Envelope<JsonElement>>(envelope)
        assertNull(decoded.data)
    }

    @ParameterizedTest(name = "{0}")
    @MethodSource("requests")
    fun `request serialises to exactly the contract field names`(endpoint: String, json: JsonElement, keys: Set<String>) {
        assertEquals(keys, json.jsonObject.keys, endpoint)
    }

    @Test
    fun `forwarded message keys equal the contract`() {
        val request = ForwardMessagesRequest(listOf(ForwardedMessage("EVCPlus", "text", "2026-11-20T10:00:00.000Z")))
        val json = GatewayClientFactory.json.encodeToJsonElement(ForwardMessagesRequest.serializer(), request)
        val message = json.jsonObject.getValue("messages").let { (it as kotlinx.serialization.json.JsonArray)[0] }
        assertEquals(setOf("senderId", "messageText", "receivedAt"), message.jsonObject.keys)
    }

    @Test
    fun `enums serialise as the contract codes`() {
        val request = StepResultRequest(1, StepOutcome.NO_SCREEN, null, null)
        val json = GatewayClientFactory.json.encodeToString(StepResultRequest.serializer(), request)
        assertEquals("""{"attemptNumber":1,"outcome":"NO_SCREEN","screenText":null,"reportedAt":null}""", json)
    }

    @Suppress("UNCHECKED_CAST")
    private fun encode(serializer: KSerializer<*>, value: Any?): JsonElement =
        strictJson.encodeToJsonElement(serializer as KSerializer<Any?>, value)

    companion object {
        private val json = GatewayClientFactory.json

        @JvmStatic
        fun responses(): List<Arguments> = listOf(
            Arguments.of("U-AUTH.01", Session.serializer()),
            Arguments.of("U-AUTH.02", Session.serializer()),
            Arguments.of("U-AUTH.04", UserProfile.serializer()),
            Arguments.of("U-DEV.01", DeviceProfile.serializer()),
            Arguments.of("U-DEV.02", HeartbeatResponse.serializer()),
            Arguments.of("U-DEV.03", ForwardMessagesResponse.serializer()),
            Arguments.of("U-DEV.04", JobResponse.serializer()),
            Arguments.of("U-DEV.05", StepVerdict.serializer()),
            Arguments.of("U-DEV.06", JobResponse.serializer()),
            Arguments.of("U-DEV.07", AbortResponse.serializer()),
        )

        @JvmStatic
        fun requests(): List<Arguments> = listOf(
            Arguments.of(
                "U-AUTH.01",
                json.encodeToJsonElement(LoginRequest.serializer(), LoginRequest("evc-cashier-01", "secret", "1.0.0")),
                setOf("username", "password", "appVersion"),
            ),
            Arguments.of(
                "U-AUTH.02",
                json.encodeToJsonElement(RefreshRequest.serializer(), RefreshRequest("ab".repeat(32))),
                setOf("refreshToken"),
            ),
            Arguments.of(
                "U-DEV.02",
                json.encodeToJsonElement(HeartbeatRequest.serializer(), HeartbeatRequest("1.0.0", null, true, false, 0)),
                setOf("appVersion", "batteryPercent", "isUssdReady", "isSmsReady", "pendingSmsCount"),
            ),
            Arguments.of(
                "U-DEV.03",
                json.encodeToJsonElement(ForwardMessagesRequest.serializer(), ForwardMessagesRequest(emptyList())),
                setOf("messages"),
            ),
            Arguments.of(
                "U-DEV.05",
                json.encodeToJsonElement(
                    StepResultRequest.serializer(),
                    StepResultRequest(1, StepOutcome.SCREEN, "Fadlan Geli PIN-kaaga", "2026-11-20T10:00:00.000Z"),
                ),
                setOf("attemptNumber", "outcome", "screenText", "reportedAt"),
            ),
            Arguments.of(
                "U-DEV.07",
                json.encodeToJsonElement(AbortRequest.serializer(), AbortRequest(1, AbortReason.APP_RESTARTED, null)),
                setOf("attemptNumber", "reasonCode", "detail"),
            ),
        )
    }
}
