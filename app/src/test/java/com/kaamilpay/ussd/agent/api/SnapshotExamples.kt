package com.kaamilpay.ussd.agent.api

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject

/**
 * Turns a gateway contract snapshot (`{"field": "string|null", ...}`, `$nullable` objects) into example JSON:
 * either with every nullable value filled, or with every nullable value null.
 */
object SnapshotExamples {

    fun readSnapshot(id: String): JsonElement {
        val stream = SnapshotExamples::class.java.getResourceAsStream("/contract/$id.json")
            ?: error("Snapshot $id is missing in src/test/resources/contract")
        val text = stream.bufferedReader().use { it.readText() }
        return Json.parseToJsonElement(text).jsonObject.getValue("data")
    }

    fun example(shape: JsonElement, fillNullable: Boolean): JsonElement = when (shape) {
        is JsonObject -> exampleObject(shape, fillNullable)
        is JsonArray -> JsonArray(shape.map { example(it, fillNullable) })
        is JsonPrimitive -> examplePrimitive(shape.content, fillNullable)
    }

    /** Every key path of a JSON value: `user.id`, `steps[].stepType`, … */
    fun keyPaths(element: JsonElement, prefix: String = ""): Set<String> {
        val paths = mutableSetOf<String>()
        when (element) {
            is JsonObject -> for ((key, value) in element) {
                val path = if (prefix.isEmpty()) key else "$prefix.$key"
                paths.add(path)
                paths.addAll(keyPaths(value, path))
            }
            is JsonArray -> for (item in element) {
                paths.addAll(keyPaths(item, "$prefix[]"))
            }
            is JsonPrimitive -> Unit
        }
        return paths
    }

    private fun exampleObject(shape: JsonObject, fillNullable: Boolean): JsonElement {
        val isNullable = shape["\$nullable"] != null
        if (isNullable && !fillNullable) {
            return JsonNull
        }
        val fields = shape.filterKeys { it != "\$nullable" }.mapValues { example(it.value, fillNullable) }
        return JsonObject(fields)
    }

    private fun examplePrimitive(type: String, fillNullable: Boolean): JsonElement {
        if (type == "null") {
            return JsonNull
        }
        val isNullable = type.endsWith("|null")
        if (isNullable && !fillNullable) {
            return JsonNull
        }
        return when (type.removeSuffix("|null")) {
            "string" -> JsonPrimitive("text")
            "instant" -> JsonPrimitive("2026-11-20T10:00:00.000Z")
            "number" -> JsonPrimitive(7)
            "boolean" -> JsonPrimitive(true)
            else -> error("Unknown snapshot type $type")
        }
    }
}
