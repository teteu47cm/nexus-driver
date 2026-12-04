package com.nexus.nexus_driver

import android.content.ComponentName
import android.content.Context
import android.content.SharedPreferences
import android.provider.Settings
import android.text.TextUtils
import com.nexus.nexus_driver.services.NexusAccessibilityService
import org.json.JSONArray
import java.util.concurrent.ConcurrentHashMap

object NexusCopilotState {
    private const val PREFS = "nexus_copilot_state"

    @Volatile var running: Boolean = false
    /** false = sem plano/trial ou ban — a11y/câmera/bubble param. */
    @Volatile var entitled: Boolean = true
    @Volatile var overlayEnabled: Boolean = true

    @Volatile var badPerKm: Double = 2.45
    @Volatile var goodPerKm: Double = 2.85
    @Volatile var badPerHour: Double = 50.0
    @Volatile var goodPerHour: Double = 65.0
    @Volatile var badRating: Double = 4.70
    @Volatile var goodRating: Double = 4.90
    @Volatile var fuelPerLiter: Double = 5.89
    @Volatile var kmPerLiter: Double = 10.0

    @Volatile var overlayPosition: String = "top"
    @Volatile var overlayTheme: String = "semaforo"
    @Volatile var overlayOpacity: Float = 1f
    @Volatile var overlayFontSize: Float = 13f
    @Volatile var overlayDurationMs: Long = 6500
    @Volatile var floatingSize: String = "grande"
    @Volatile var colorBlind: Boolean = false
    @Volatile var metricsCsv: String = "perKm,perHour,rating,profit"

    @Volatile var voiceEnabled: Boolean = false
    @Volatile var autoScreenshot: Boolean = false
    @Volatile var passengerMessageEnabled: Boolean = true
    @Volatile var passengerMessage: String = "ola, estou a caminho"
    @Volatile var mapsNotification: Boolean = true
    @Volatile var cameraFront: Boolean = true
    @Volatile var bubbleEnabled: Boolean = true

    private val enabledPackages = ConcurrentHashMap.newKeySet<String>().apply {
        add("com.ubercab.driver")
        add("com.app99.driver")
    }

    val monitoredPackages: Set<String>
        get() = enabledPackages.toSet()

    private fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun load(context: Context) {
        val p = prefs(context)
        running = p.getBoolean("running", false)
        entitled = p.getBoolean("entitled", true)
        overlayEnabled = p.getBoolean("overlayEnabled", true)
        badPerKm = p.getFloat("badPerKm", 2.45f).toDouble()
        goodPerKm = p.getFloat("goodPerKm", 2.85f).toDouble()
        badPerHour = p.getFloat("badPerHour", 50f).toDouble()
        goodPerHour = p.getFloat("goodPerHour", 65f).toDouble()
        badRating = p.getFloat("badRating", 4.70f).toDouble()
        goodRating = p.getFloat("goodRating", 4.90f).toDouble()
        fuelPerLiter = p.getFloat("fuelPerLiter", 5.89f).toDouble()
        kmPerLiter = p.getFloat("kmPerLiter", 10f).toDouble()
        overlayPosition = p.getString("overlayPosition", "top") ?: "top"
        overlayTheme = p.getString("overlayTheme", "semaforo") ?: "semaforo"
        overlayOpacity = p.getFloat("overlayOpacity", 1f)
        overlayFontSize = p.getFloat("overlayFontSize", 13f)
        overlayDurationMs = p.getLong("overlayDurationMs", 6500)
        floatingSize = p.getString("floatingSize", "grande") ?: "grande"
        colorBlind = p.getBoolean("colorBlind", false)
        metricsCsv = p.getString(
            "metricsCsv",
            "perKm,perHour,rating,profit",
        ) ?: "perKm,perHour,rating,profit"
        // Migra ordem antiga (value/distance/time) para o padrão GigU do live_0065
        if (metricsCsv.startsWith("value,") ||
            metricsCsv.contains(",distance,") ||
            metricsCsv == "value,perKm,distance,rating,perHour,time"
        ) {
            metricsCsv = "perKm,perHour,rating,profit"
        }
        voiceEnabled = p.getBoolean("voiceEnabled", false)
        autoScreenshot = p.getBoolean("autoScreenshot", false)
        passengerMessageEnabled = p.getBoolean("passengerMessageEnabled", true)
        passengerMessage = p.getString("passengerMessage", "ola, estou a caminho")
            ?: "ola, estou a caminho"
        mapsNotification = p.getBoolean("mapsNotification", true)
        cameraFront = p.getBoolean("cameraFront", true)
        bubbleEnabled = p.getBoolean("bubbleEnabled", true)
        val pkgs = p.getStringSet("packages", null)
        if (pkgs != null) {
            enabledPackages.clear()
            enabledPackages.addAll(pkgs)
        }
    }

    fun persist(context: Context) {
        prefs(context).edit()
            .putBoolean("running", running)
            .putBoolean("entitled", entitled)
            .putBoolean("overlayEnabled", overlayEnabled)
            .putFloat("badPerKm", badPerKm.toFloat())
            .putFloat("goodPerKm", goodPerKm.toFloat())
            .putFloat("badPerHour", badPerHour.toFloat())
            .putFloat("goodPerHour", goodPerHour.toFloat())
            .putFloat("badRating", badRating.toFloat())
            .putFloat("goodRating", goodRating.toFloat())
            .putFloat("fuelPerLiter", fuelPerLiter.toFloat())
            .putFloat("kmPerLiter", kmPerLiter.toFloat())
            .putString("overlayPosition", overlayPosition)
            .putString("overlayTheme", overlayTheme)
            .putFloat("overlayOpacity", overlayOpacity)
            .putFloat("overlayFontSize", overlayFontSize)
            .putLong("overlayDurationMs", overlayDurationMs)
            .putString("floatingSize", floatingSize)
            .putBoolean("colorBlind", colorBlind)
            .putString("metricsCsv", metricsCsv)
            .putBoolean("voiceEnabled", voiceEnabled)
            .putBoolean("autoScreenshot", autoScreenshot)
            .putBoolean("passengerMessageEnabled", passengerMessageEnabled)
            .putString("passengerMessage", passengerMessage)
            .putBoolean("mapsNotification", mapsNotification)
            .putBoolean("cameraFront", cameraFront)
            .putBoolean("bubbleEnabled", bubbleEnabled)
            .putStringSet("packages", enabledPackages.toSet())
            .apply()
    }

    fun setRunning(context: Context, value: Boolean) {
        running = value
        persist(context)
        // Garante que o serviço de acessibilidade já conectado reaja na hora
        NexusAccessibilityService.notifyRunningChanged()
    }

    fun setEntitled(context: Context, value: Boolean) {
        entitled = value
        persist(context)
        if (!value) {
            running = false
            persist(context)
            NexusAccessibilityService.notifyRunningChanged()
        }
    }

    fun setPackageEnabled(packageName: String, enabled: Boolean) {
        if (enabled) enabledPackages.add(packageName) else enabledPackages.remove(packageName)
    }

    fun setMonitoredPackages(packages: Collection<String>) {
        enabledPackages.clear()
        enabledPackages.addAll(packages)
    }

    fun applyAppearance(map: Map<*, *>) {
        (map["position"] as? String)?.let { overlayPosition = it }
        (map["theme"] as? String)?.let { overlayTheme = it }
        (map["opacity"] as? Number)?.let { overlayOpacity = it.toFloat().coerceIn(0.2f, 1f) }
        (map["fontSize"] as? Number)?.let { overlayFontSize = it.toFloat().coerceIn(11f, 22f) }
        (map["durationSec"] as? Number)?.let {
            overlayDurationMs = (it.toInt().coerceIn(2, 20) * 1000L)
        }
        (map["floatingSize"] as? String)?.let { floatingSize = it }
        (map["colorBlind"] as? Boolean)?.let { colorBlind = it }
        val metrics = map["metrics"]
        when (metrics) {
            is List<*> -> metricsCsv = metrics.joinToString(",")
            is JSONArray -> {
                val list = mutableListOf<String>()
                for (i in 0 until metrics.length()) list.add(metrics.getString(i))
                metricsCsv = list.joinToString(",")
            }
        }
    }

    fun applyFeatures(map: Map<*, *>) {
        (map["voice"] as? Boolean)?.let { voiceEnabled = it }
        (map["autoScreenshot"] as? Boolean)?.let { autoScreenshot = it }
        (map["passengerMessageEnabled"] as? Boolean)?.let { passengerMessageEnabled = it }
        (map["passengerMessage"] as? String)?.let { passengerMessage = it }
        (map["mapsNotification"] as? Boolean)?.let { mapsNotification = it }
    }

    /** Lucro = valor − (km ÷ consumo × preço do litro). */
    fun estimatedProfit(value: Double, distanceKm: Double): Double {
        if (kmPerLiter <= 0.0) return value
        val fuelCost = (distanceKm / kmPerLiter) * fuelPerLiter
        return value - fuelCost
    }

    fun verdict(perKm: Double, perHour: Double, rating: Double = 0.0): String {
        var score = 0
        score += when {
            perKm >= goodPerKm -> 2
            perKm >= badPerKm -> 1
            else -> 0
        }
        score += when {
            perHour >= goodPerHour -> 2
            perHour >= badPerHour -> 1
            else -> 0
        }
        if (rating >= goodRating) score += 1
        else if (rating > 0 && rating < badRating) score -= 1
        return when {
            score >= 4 -> "good"
            score >= 2 -> "avg"
            else -> "bad"
        }
    }

    fun isAccessibilityServiceEnabled(context: Context): Boolean {
        // Flag ao vivo — mais confiável que o Settings após o serviço conectar
        if (NexusAccessibilityService.isConnected) return true

        val expected = ComponentName(context, NexusAccessibilityService::class.java)
        val full = expected.flattenToString()
        val short = expected.flattenToShortString()

        val enabled = Settings.Secure.getString(
            context.contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
        )
        if (!enabled.isNullOrBlank()) {
            val splitter = TextUtils.SimpleStringSplitter(':')
            splitter.setString(enabled)
            while (splitter.hasNext()) {
                val next = splitter.next()
                if (next.equals(full, ignoreCase = true) ||
                    next.equals(short, ignoreCase = true)
                ) {
                    return true
                }
            }
        }

        // Fallback AccessibilityManager (Samsung às vezes diverge do Secure setting)
        return try {
            val am =
                context.getSystemService(Context.ACCESSIBILITY_SERVICE) as? android.view.accessibility.AccessibilityManager
                    ?: return false
            am.getEnabledAccessibilityServiceList(
                android.accessibilityservice.AccessibilityServiceInfo.FEEDBACK_ALL_MASK,
            ).any { info ->
                val id = info.resolveInfo?.serviceInfo?.let {
                    ComponentName(it.packageName, it.name).flattenToString()
                } ?: info.id
                id.equals(full, ignoreCase = true) ||
                    id.equals(short, ignoreCase = true) ||
                    id.contains("NexusAccessibilityService", ignoreCase = true)
            }
        } catch (_: Exception) {
            false
        }
    }
}
