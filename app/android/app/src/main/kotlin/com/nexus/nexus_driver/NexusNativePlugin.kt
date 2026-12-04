package com.nexus.nexus_driver

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.Manifest
import android.content.pm.PackageManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.nexus.nexus_driver.camera.NexusCameraRecorder
import com.nexus.nexus_driver.offer.NexusAssist
import com.nexus.nexus_driver.offer.NexusOfferBus
import com.nexus.nexus_driver.offer.NexusSurgeRadar
import com.nexus.nexus_driver.offer.NexusSurgeScout
import com.nexus.nexus_driver.overlay.NexusBubbleRegistry
import com.nexus.nexus_driver.overlay.NexusOverlayRegistry
import com.nexus.nexus_driver.services.NexusCameraService
import com.nexus.nexus_driver.services.NexusForegroundService
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

object NexusNativePlugin {
    private const val METHOD_CHANNEL = "com.nexus.nexus_driver/native"
    private const val EVENT_CHANNEL = "com.nexus.nexus_driver/offers"
    private var methodChannel: MethodChannel? = null

    fun register(engine: FlutterEngine, activity: MainActivity) {
        NexusCopilotState.load(activity)
        NexusAssist.ensureTts(activity)

        val channel = MethodChannel(engine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
        methodChannel = channel
        channel.setMethodCallHandler {
                call,
                result,
            ->
            when (call.method) {
                "isCopilotRunning" -> result.success(NexusCopilotState.running)
                "startCopilot" -> {
                    NexusCopilotState.load(activity)
                    if (!NexusCopilotState.entitled) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    // Cartão precisa estar habilitado pra aparecer nas ofertas
                    NexusCopilotState.overlayEnabled = true
                    NexusCopilotState.persist(activity)
                    maybeRequestNotificationPermission(activity)
                    maybeRequestBatteryExemption(activity)
                    try {
                        val intent = Intent(activity, NexusForegroundService::class.java)
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            activity.startForegroundService(intent)
                        } else {
                            activity.startService(intent)
                        }
                    } catch (e: Exception) {
                        // Mesmo se o FGS falhar, marca running pra a11y processar ofertas
                        android.util.Log.e("NexusNative", "FGS start failed", e)
                    }
                    NexusCopilotState.setRunning(activity, true)
                    if (NexusCopilotState.bubbleEnabled && Settings.canDrawOverlays(activity)) {
                        NexusBubbleRegistry.show(activity)
                    }
                    result.success(true)
                }
                "setEntitled" -> {
                    val entitled = call.argument<Boolean>("entitled") ?: true
                    NexusCopilotState.setEntitled(activity, entitled)
                    if (!entitled) {
                        try {
                            val intent = Intent(activity, NexusForegroundService::class.java).apply {
                                action = NexusForegroundService.ACTION_STOP
                            }
                            activity.startService(intent)
                        } catch (_: Exception) {
                        }
                        NexusOverlayRegistry.hide()
                        NexusBubbleRegistry.hide()
                        NexusCameraService.stop(activity)
                    }
                    result.success(true)
                }
                "requestNotificationPermission" -> {
                    maybeRequestNotificationPermission(activity)
                    result.success(areNotificationsAllowed(activity))
                }
                "areNotificationsEnabled" -> {
                    result.success(areNotificationsAllowed(activity))
                }
                "notifyBillingReminder" -> {
                    maybeRequestNotificationPermission(activity)
                    val title = call.argument<String>("title") ?: "Renove o Nexus"
                    val body = call.argument<String>("body")
                        ?: "Seu plano acabou. Renove para voltar a usar o copiloto."
                    NexusAssist.notifyBillingReminder(activity, title, body)
                    result.success(true)
                }
                "notifyLastOffer" -> {
                    maybeRequestNotificationPermission(activity)
                    val appName = call.argument<String>("appName") ?: "Uber"
                    val value = call.argument<Double>("value") ?: 0.0
                    val perKm = call.argument<Double>("perKm") ?: 0.0
                    val verdict = call.argument<String>("verdict") ?: "avg"
                    val pickup = call.argument<String>("pickup")
                    val destination = call.argument<String>("destination")
                    val distanceKm = call.argument<Double>("distanceKm") ?: 0.0
                    val minutes = call.argument<Int>("minutes")
                        ?: (call.argument<Double>("minutes")?.toInt() ?: 0)
                    val rating = call.argument<Double>("rating") ?: 0.0
                    val passengerTrips = call.argument<Int>("passengerTrips")
                        ?: (call.argument<Number>("passengerTrips")?.toInt() ?: 0)
                    if (value > 0) {
                        NexusAssist.notifyOffer(
                            activity,
                            appName,
                            value,
                            perKm,
                            verdict,
                            pickup,
                            destination,
                            distanceKm = distanceKm,
                            minutes = minutes,
                            rating = rating,
                            passengerTrips = passengerTrips,
                        )
                    }
                    result.success(true)
                }
                "stopCopilot" -> {
                    val intent = Intent(activity, NexusForegroundService::class.java).apply {
                        action = NexusForegroundService.ACTION_STOP
                    }
                    activity.startService(intent)
                    NexusCopilotState.setRunning(activity, false)
                    NexusOverlayRegistry.hide()
                    NexusBubbleRegistry.hide()
                    result.success(true)
                }
                "isAccessibilityEnabled" -> {
                    result.success(NexusCopilotState.isAccessibilityServiceEnabled(activity))
                }
                "openAccessibilitySettings" -> {
                    activity.startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                    result.success(null)
                }
                "canDrawOverlays" -> result.success(Settings.canDrawOverlays(activity))
                "requestOverlayPermission" -> {
                    if (!Settings.canDrawOverlays(activity)) {
                        val uri = Uri.parse("package:${activity.packageName}")
                        activity.startActivity(
                            Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, uri),
                        )
                    }
                    result.success(null)
                }
                "setOverlayEnabled" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: true
                    NexusCopilotState.overlayEnabled = enabled
                    NexusCopilotState.persist(activity)
                    if (!enabled) NexusOverlayRegistry.hide()
                    result.success(true)
                }
                "setMonitoredPackages" -> {
                    @Suppress("UNCHECKED_CAST")
                    val packages = call.arguments as? List<String> ?: emptyList()
                    NexusCopilotState.setMonitoredPackages(packages)
                    NexusCopilotState.persist(activity)
                    result.success(true)
                }
                "setPackageEnabled" -> {
                    val pkg = call.argument<String>("package") ?: ""
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    if (pkg.isNotEmpty()) {
                        NexusCopilotState.setPackageEnabled(pkg, enabled)
                        NexusCopilotState.persist(activity)
                    }
                    result.success(true)
                }
                "getMonitoredPackages" -> {
                    result.success(NexusCopilotState.monitoredPackages.toList())
                }
                "setTargets" -> {
                    call.argument<Double>("badPerKm")?.let { NexusCopilotState.badPerKm = it }
                    call.argument<Double>("goodPerKm")?.let { NexusCopilotState.goodPerKm = it }
                    call.argument<Double>("perKm")?.let { NexusCopilotState.goodPerKm = it }
                    call.argument<Double>("badPerHour")?.let { NexusCopilotState.badPerHour = it }
                    call.argument<Double>("goodPerHour")?.let { NexusCopilotState.goodPerHour = it }
                    call.argument<Double>("perHour")?.let { NexusCopilotState.goodPerHour = it }
                    call.argument<Double>("badRating")?.let { NexusCopilotState.badRating = it }
                    call.argument<Double>("goodRating")?.let { NexusCopilotState.goodRating = it }
                    call.argument<Double>("fuelPerLiter")?.let { NexusCopilotState.fuelPerLiter = it }
                    call.argument<Double>("kmPerLiter")?.let {
                        NexusCopilotState.kmPerLiter = it.coerceAtLeast(1.0)
                    }
                    NexusCopilotState.persist(activity)
                    result.success(true)
                }
                "setAppearance" -> {
                    @Suppress("UNCHECKED_CAST")
                    val map = call.arguments as? Map<*, *> ?: emptyMap<String, Any>()
                    NexusCopilotState.applyAppearance(map)
                    NexusCopilotState.persist(activity)
                    result.success(true)
                }
                "setFeatures" -> {
                    @Suppress("UNCHECKED_CAST")
                    val map = call.arguments as? Map<*, *> ?: emptyMap<String, Any>()
                    NexusCopilotState.applyFeatures(map)
                    NexusCopilotState.persist(activity)
                    if (NexusCopilotState.voiceEnabled) NexusAssist.ensureTts(activity)
                    result.success(true)
                }
                "showShortcutBubble" -> {
                    NexusBubbleRegistry.show(activity)
                    result.success(true)
                }
                "hideShortcutBubble" -> {
                    NexusBubbleRegistry.hide()
                    result.success(true)
                }
                "isCameraRecording" -> result.success(NexusCameraRecorder.isRecording)
                "hasCameraPermission" -> {
                    result.success(
                        ContextCompat.checkSelfPermission(
                            activity,
                            Manifest.permission.CAMERA,
                        ) == PackageManager.PERMISSION_GRANTED,
                    )
                }
                "requestCameraPermission" -> {
                    ActivityCompat.requestPermissions(
                        activity,
                        arrayOf(Manifest.permission.CAMERA),
                        4401,
                    )
                    result.success(null)
                }
                "startCameraRecord" -> {
                    if (!NexusCopilotState.entitled) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val front = call.argument<Boolean>("front") ?: true
                    NexusCopilotState.cameraFront = front
                    NexusCopilotState.persist(activity)
                    if (ContextCompat.checkSelfPermission(
                            activity,
                            Manifest.permission.CAMERA,
                        ) != PackageManager.PERMISSION_GRANTED
                    ) {
                        ActivityCompat.requestPermissions(
                            activity,
                            arrayOf(Manifest.permission.CAMERA),
                            4401,
                        )
                        result.success(false)
                    } else {
                        result.success(NexusCameraService.start(activity))
                    }
                }
                "stopCameraRecord" -> {
                    NexusCameraService.stop(activity)
                    result.success(true)
                }
                "listCameraVideos" -> {
                    result.success(NexusCameraRecorder.listLocalVideos(activity))
                }
                "openUrl" -> {
                    val url = call.argument<String>("url") ?: ""
                    if (url.isBlank()) {
                        result.success(false)
                    } else {
                        try {
                            activity.startActivity(
                                Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                },
                            )
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                }
                "readSurgeNow" -> {
                    result.success(NexusSurgeScout.readNow())
                }
                "scanSurgeProduct" -> {
                    val product = call.argument<String>("product") ?: "Uber Por Tempo"
                    val restore = call.argument<Boolean>("restore") ?: true
                    NexusSurgeScout.scanProduct(product, restore) { payload ->
                        // callback já no main do scout
                        result.success(payload)
                    }
                }
                "testSurgeRadar" -> {
                    result.success(NexusSurgeRadar.selfTest())
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(engine.dartExecutor.binaryMessenger, EVENT_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    if (events == null) {
                        NexusOfferBus.setSink(null)
                        return
                    }
                    NexusOfferBus.setSink { payload -> events.success(payload) }
                }

                override fun onCancel(arguments: Any?) {
                    NexusOfferBus.setSink(null)
                }
            },
        )
    }

    /** Abre a aba Histórico no Flutter (toque na notificação da última corrida). */
    fun openHistory() {
        try {
            methodChannel?.invokeMethod("openHistory", null)
        } catch (e: Exception) {
            android.util.Log.w("NexusNative", "openHistory", e)
        }
    }

    private fun areNotificationsAllowed(activity: MainActivity): Boolean {
        val nm = activity.getSystemService(android.app.NotificationManager::class.java)
            ?: return true
        return nm.areNotificationsEnabled()
    }

    /** Android 13+ bloqueia notificação da última corrida sem POST_NOTIFICATIONS. */
    private fun maybeRequestNotificationPermission(activity: MainActivity) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        val granted = ContextCompat.checkSelfPermission(
            activity,
            Manifest.permission.POST_NOTIFICATIONS,
        ) == PackageManager.PERMISSION_GRANTED
        if (granted) return
        ActivityCompat.requestPermissions(
            activity,
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            4402,
        )
    }

    /** Samsung/Android mata serviço em background — pede isenção no máximo uma vez. */
    private fun maybeRequestBatteryExemption(activity: MainActivity) {
        try {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
            val prefs = activity.getSharedPreferences("nexus_copilot_state", 0)
            if (prefs.getBoolean("batteryOptAsked", false)) return
            val pm = activity.getSystemService(PowerManager::class.java) ?: return
            if (pm.isIgnoringBatteryOptimizations(activity.packageName)) {
                prefs.edit().putBoolean("batteryOptAsked", true).apply()
                return
            }
            prefs.edit().putBoolean("batteryOptAsked", true).apply()
            activity.startActivity(
                Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                    data = Uri.parse("package:${activity.packageName}")
                },
            )
        } catch (_: Exception) {
            // Alguns OEMs bloqueiam o intent direto — ignora
        }
    }
}
