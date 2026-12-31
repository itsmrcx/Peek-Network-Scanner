package com.peekmyip.peek

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import org.json.JSONArray
import org.json.JSONObject
import java.util.Date

data class ScanMergeResult(val newDevices: List<LocalDevice>, val annotations: Map<String, DeviceAnnotation>)

/** Local-only history, labels, favourites and confirmations. Stored as a small JSON document in SharedPreferences. */
class DeviceStore(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences("peek_devices", Context.MODE_PRIVATE)

    var annotations by mutableStateOf<Map<String, DeviceAnnotation>>(emptyMap())
        private set
    var hasBaseline by mutableStateOf(false)
        private set

    init { load() }

    private fun load() {
        val raw = prefs.getString("payload", null) ?: return
        try {
            val root = JSONObject(raw)
            hasBaseline = root.optBoolean("hasBaseline", false)
            val map = LinkedHashMap<String, DeviceAnnotation>()
            val objects = root.optJSONObject("annotations") ?: JSONObject()
            for (key in objects.keys()) {
                objects.optJSONObject(key)?.let { map[key] = annotationFromJson(key, it) }
            }
            annotations = map
        } catch (_: Exception) {
            annotations = emptyMap()
            hasBaseline = false
        }
    }

    private fun save() {
        try {
            val objects = JSONObject()
            for ((key, annotation) in annotations) objects.put(key, annotationToJson(annotation))
            val root = JSONObject().put("version", 1).put("hasBaseline", hasBaseline).put("annotations", objects)
            prefs.edit().putString("payload", root.toString()).apply()
        } catch (_: Exception) {
            // Best effort; the in-memory state stays usable for this session.
        }
    }

    private fun annotationToJson(a: DeviceAnnotation): JSONObject {
        val ports = JSONArray()
        for (p in a.lastOpenPorts) {
            ports.put(JSONObject().put("port", p.port).put("service", p.service).put("risk", p.risk.name)
                .put("category", p.category.name).put("latencyMs", p.latencyMs ?: JSONObject.NULL).put("banner", p.banner ?: JSONObject.NULL))
        }
        return JSONObject()
            .put("key", a.key).put("userLabel", a.userLabel ?: JSONObject.NULL).put("isTrusted", a.isTrusted)
            .put("isFavorite", a.isFavorite).put("notes", a.notes).put("ip", a.ip).put("mac", a.mac ?: JSONObject.NULL)
            .put("lastKnownName", a.lastKnownName ?: JSONObject.NULL).put("kind", a.kind.name)
            .put("vendor", a.vendor ?: JSONObject.NULL).put("model", a.model ?: JSONObject.NULL)
            .put("firstSeen", a.firstSeen.time).put("lastSeen", a.lastSeen.time).put("timesSeen", a.timesSeen)
            .put("lastOpenPorts", ports).put("lastNetwork", a.lastNetwork ?: JSONObject.NULL)
    }

    private fun annotationFromJson(key: String, o: JSONObject): DeviceAnnotation {
        val ports = ArrayList<OpenPort>()
        val arr = o.optJSONArray("lastOpenPorts") ?: JSONArray()
        for (i in 0 until arr.length()) {
            val p = arr.optJSONObject(i) ?: continue
            ports.add(OpenPort(
                port = p.optInt("port"), service = p.optString("service"), risk = RiskLevel.fromName(p.optString("risk")),
                category = runCatching { PortCategory.valueOf(p.optString("category")) }.getOrDefault(PortCategory.other),
                latencyMs = if (p.isNull("latencyMs")) null else p.optDouble("latencyMs"),
                banner = if (p.isNull("banner")) null else p.optString("banner")
            ))
        }
        return DeviceAnnotation(
            key = o.optString("key", key), userLabel = o.optStringOrNull("userLabel"), isTrusted = o.optBoolean("isTrusted"),
            isFavorite = o.optBoolean("isFavorite"), notes = o.optString("notes"), ip = o.optString("ip"),
            mac = o.optStringOrNull("mac"), lastKnownName = o.optStringOrNull("lastKnownName"),
            kind = runCatching { DeviceKind.valueOf(o.optString("kind")) }.getOrDefault(DeviceKind.unknown),
            vendor = o.optStringOrNull("vendor"), model = o.optStringOrNull("model"),
            firstSeen = Date(o.optLong("firstSeen", System.currentTimeMillis())),
            lastSeen = Date(o.optLong("lastSeen", System.currentTimeMillis())), timesSeen = o.optInt("timesSeen", 1),
            lastOpenPorts = ports, lastNetwork = o.optStringOrNull("lastNetwork")
        )
    }

    private fun JSONObject.optStringOrNull(name: String): String? = if (isNull(name) || !has(name)) null else optString(name).takeIf { it.isNotEmpty() }

    /** Merges a finished scan. The first successful scan only sets the baseline and raises no alerts. */
    @Synchronized
    fun apply(devices: List<LocalDevice>, networkKey: String? = null): ScanMergeResult {
        if (devices.isEmpty()) return ScanMergeResult(emptyList(), annotations)
        val now = Date()
        val wasBaseline = hasBaseline
        val next = annotations.toMutableMap()
        val newDevices = ArrayList<LocalDevice>()
        for (device in devices) {
            var matchedKey: String? = null
            if (next.containsKey(device.identityKey)) {
                matchedKey = device.identityKey
            } else if (device.mac != null) {
                val candidate = next.values.firstOrNull { it.ip == device.ip && it.mac == null }
                if (candidate != null) {
                    next.remove(candidate.key)
                    val migrated = candidate.copy(key = device.identityKey, mac = device.mac)
                    next[migrated.key] = migrated
                    matchedKey = migrated.key
                }
            }
            if (matchedKey != null) {
                val old = next[matchedKey]!!
                old.ip = device.ip
                if (device.mac != null) old.mac = device.mac
                if (device.hasFriendlyName) old.lastKnownName = device.resolvedName
                old.kind = device.kind
                if (device.makerLine != null) old.vendor = device.makerLine
                if (device.modelLine != null) old.model = device.modelLine
                old.lastSeen = now
                old.timesSeen += 1
                old.lastOpenPorts = device.openPorts
                if (networkKey != null) old.lastNetwork = networkKey
                next[matchedKey] = old
            } else {
                val annotation = DeviceAnnotation(
                    key = device.identityKey, ip = device.ip, mac = device.mac,
                    lastKnownName = if (device.hasFriendlyName) device.resolvedName else null,
                    kind = device.kind, vendor = device.makerLine, model = device.modelLine,
                    firstSeen = now, lastSeen = now, timesSeen = 1, lastOpenPorts = device.openPorts, lastNetwork = networkKey
                )
                next[annotation.key] = annotation
                if (wasBaseline) newDevices.add(device)
            }
        }
        if (!wasBaseline) hasBaseline = true
        annotations = next
        save()
        return ScanMergeResult(newDevices, annotations)
    }

    fun annotation(key: String): DeviceAnnotation? = annotations[key]

    @Synchronized
    fun rename(key: String, label: String?) {
        val annotation = annotations[key]?.copy() ?: return
        val trimmed = label?.trim()?.take(40) ?: ""
        annotation.userLabel = trimmed.ifEmpty { null }
        val next = annotations.toMutableMap(); next[key] = annotation; annotations = next; save()
    }

    @Synchronized
    fun setTrusted(key: String, trusted: Boolean) {
        val annotation = annotations[key]?.copy() ?: return
        if (annotation.isTrusted == trusted) return
        annotation.isTrusted = trusted
        val next = annotations.toMutableMap(); next[key] = annotation; annotations = next; save()
    }

    @Synchronized
    fun setFavorite(key: String, favorite: Boolean) {
        val annotation = annotations[key]?.copy() ?: return
        if (annotation.isFavorite == favorite) return
        annotation.isFavorite = favorite
        val next = annotations.toMutableMap(); next[key] = annotation; annotations = next; save()
    }

    @Synchronized
    fun setNotes(key: String, notes: String) {
        val annotation = annotations[key]?.copy() ?: return
        val trimmed = notes.take(500)
        if (annotation.notes == trimmed) return
        annotation.notes = trimmed
        val next = annotations.toMutableMap(); next[key] = annotation; annotations = next; save()
    }

    @Synchronized
    fun forget(key: String) {
        if (!annotations.containsKey(key)) return
        val next = annotations.toMutableMap(); next.remove(key); annotations = next; save()
    }

    @Synchronized
    fun resetAll() {
        annotations = emptyMap()
        hasBaseline = false
        save()
    }

    val knownCount: Int get() = annotations.size
    val trustedCount: Int get() = annotations.values.count { it.isTrusted }
    val unconfirmedCount: Int get() = annotations.values.count { !it.isTrusted }
    val favoriteCount: Int get() = annotations.values.count { it.isFavorite }
    val knownDevices: List<DeviceAnnotation> get() = annotations.values.sortedByDescending { it.lastSeen }
}

fun knownDevice(annotation: DeviceAnnotation): LocalDevice =
    LocalDevice(identityKey = annotation.key, ip = annotation.ip).apply {
        mac = annotation.mac
        hostname = annotation.lastKnownName
        kind = annotation.kind
        vendor = annotation.vendor
        model = annotation.model
        openPorts = annotation.lastOpenPorts
        isOnline = false
        firstSeen = annotation.firstSeen
        lastSeen = annotation.lastSeen
    }
