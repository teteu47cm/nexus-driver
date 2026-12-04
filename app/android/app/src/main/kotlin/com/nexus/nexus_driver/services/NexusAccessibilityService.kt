package com.nexus.nexus_driver.services

import android.accessibilityservice.AccessibilityService
import android.content.Intent
import android.graphics.Bitmap
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.util.Log
import android.view.Display
import android.view.accessibility.AccessibilityEvent
import com.nexus.nexus_driver.NexusCopilotState
import com.nexus.nexus_driver.offer.NexusAssist
import com.nexus.nexus_driver.offer.NexusOfferBus
import com.nexus.nexus_driver.offer.NexusOfferParser
import com.nexus.nexus_driver.offer.NexusOcrEngine
import com.nexus.nexus_driver.offer.NexusSurgeRadar
import com.nexus.nexus_driver.offer.ParsedOffer
import com.nexus.nexus_driver.offer.SurgeReading
import com.nexus.nexus_driver.overlay.NexusBubbleRegistry
import com.nexus.nexus_driver.overlay.NexusOverlayManager
import com.nexus.nexus_driver.overlay.NexusOverlayRegistry
import java.util.concurrent.atomic.AtomicBoolean

class NexusAccessibilityService : AccessibilityService() {
    private lateinit var overlay: NexusOverlayManager
    private var lastPackage: String = ""
    private var lastFingerprint: String = ""
    private var lastEmitAt: Long = 0L
    private var lastOcrAt: Long = 0L
    private var lastSurgeKey: String = ""
    private var lastSurgeAt: Long = 0L
    private val main = Handler(Looper.getMainLooper())
    private var hideRunnable: Runnable? = null
    private var pollRunnable: Runnable? = null
    private val ocrBusy = AtomicBoolean(false)
    private val workerThread = HandlerThread("nexus-ocr").also { it.start() }
    private val worker by lazy { Handler(workerThread.looper) }

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        isConnected = true
        NexusCopilotState.load(this)
        overlay = NexusOverlayManager(this).also { NexusOverlayRegistry.manager = it }
        Log.i(TAG, "a11y connected running=${NexusCopilotState.running} pkgs=${NexusCopilotState.monitoredPackages}")
        applyRunningState()
    }

    /** Chamado quando o motor liga/desliga depois do serviço já conectado. */
    fun applyRunningState() {
        if (!::overlay.isInitialized) return
        if (NexusCopilotState.running) {
            ensureForegroundService()
            if (NexusCopilotState.bubbleEnabled) {
                NexusBubbleRegistry.show(this)
            }
            // Polling só quando estiver num app monitorado — startPolling é idempotente
            if (lastPackage in NexusCopilotState.monitoredPackages) {
                startPolling()
            }
            Log.i(TAG, "motor ON — a11y pronto pkgs=${NexusCopilotState.monitoredPackages}")
        } else {
            stopPolling()
            overlay.hide()
            Log.i(TAG, "motor OFF")
        }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        if (!NexusCopilotState.running || !NexusCopilotState.entitled) return

        val pkg = event.packageName?.toString() ?: return
        if (!NexusCopilotState.monitoredPackages.contains(pkg)) {
            if (lastPackage in NexusCopilotState.monitoredPackages) {
                stopPolling()
                // Só esconde se não estiver no meio da duração do cartão
                if (!hasFreshOffer()) overlay.hide()
            }
            lastPackage = pkg
            return
        }

        lastPackage = pkg
        if (!NexusCopilotState.overlayEnabled) return
        startPolling()

        val interesting = event.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED ||
            event.eventType == AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED ||
            event.eventType == AccessibilityEvent.TYPE_WINDOWS_CHANGED
        if (!interesting) return

        // Árvore primeiro (rápido). OCR só se não achou e não tem cartão fresco.
        if (tryParseFromTree(pkg)) return
        if (!hasFreshOffer()) {
            maybeOcr(pkg, force = false)
        }
    }

    private fun hasFreshOffer(): Boolean {
        if (!::overlay.isInitialized) return false
        if (!overlay.showingOffer) return false
        val age = System.currentTimeMillis() - lastEmitAt
        return age < NexusCopilotState.overlayDurationMs
    }

    private fun tryParseFromTree(pkg: String): Boolean {
        return try {
            val root = rootInActiveWindow ?: return false
            val lines = try {
                NexusOfferParser.collectTexts(root)
            } finally {
                try {
                    root.recycle()
                } catch (_: Exception) {
                }
            }
            maybeEmitSurge(lines)
            val offer = NexusOfferParser.parse(pkg, lines) ?: return false
            publishOffer(offer)
            true
        } catch (e: Exception) {
            Log.e(TAG, "tryParseFromTree", e)
            false
        }
    }

    /** Radar passivo: banner "Próxima viagem: +R$ X" + pins do mapa. */
    private fun maybeEmitSurge(lines: List<String>) {
        val reading = NexusSurgeRadar.extract(lines) ?: return
        val key = "${reading.source}:${reading.amount}:${reading.display}"
        val now = System.currentTimeMillis()
        if (key == lastSurgeKey && now - lastSurgeAt < 8_000L) return
        lastSurgeKey = key
        lastSurgeAt = now
        Log.i(TAG, "surge ${reading.display} src=${reading.source} raw=${reading.raw}")
        val pins = NexusSurgeRadar.extractAll(lines).map { r ->
            mapOf(
                "amount" to (r.amount ?: 0.0),
                "display" to r.display,
                "source" to r.source,
                "label" to r.label,
            )
        }
        NexusOfferBus.emit(
            mapOf(
                "type" to "surge",
                "amount" to (reading.amount ?: 0.0),
                "label" to reading.label,
                "source" to reading.source,
                "raw" to reading.raw,
                "display" to reading.display,
                "pins" to pins,
                "ts" to now,
            ),
        )
    }

    private fun startPolling() {
        if (pollRunnable != null) return
        val r = object : Runnable {
            override fun run() {
                if (!NexusCopilotState.running ||
                    !NexusCopilotState.entitled ||
                    !NexusCopilotState.overlayEnabled
                ) {
                    pollRunnable = null
                    return
                }
                val pkg = lastPackage
                if (pkg in NexusCopilotState.monitoredPackages) {
                    val parsed = tryParseFromTree(pkg)
                    // Não dispara OCR enquanto o cartão ainda está na tela —
                    // isso era o que “apagava” o cálculo o tempo todo.
                    if (!parsed && !hasFreshOffer()) {
                        maybeOcr(pkg, force = true)
                    }
                }
                main.postDelayed(this, 1_200)
            }
        }
        pollRunnable = r
        main.postDelayed(r, 400)
    }

    private fun stopPolling() {
        pollRunnable?.let { main.removeCallbacks(it) }
        pollRunnable = null
    }

    private fun maybeOcr(pkg: String, force: Boolean) {
        val now = System.currentTimeMillis()
        val minGap = if (force) 2_200L else 1_800L
        if (now - lastOcrAt < minGap) return
        if (!ocrBusy.compareAndSet(false, true)) return
        lastOcrAt = now

        // Esconde só se NÃO há oferta fresca (senão o usuário perde o cálculo)
        val delayHide = if (hasFreshOffer()) {
            0L
        } else {
            if (::overlay.isInitialized) overlay.hide()
            60L
        }
        main.postDelayed({ requestOcr(pkg) }, delayHide)
    }

    private fun requestOcr(pkg: String) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            ocrBusy.set(false)
            Log.w(TAG, "OCR precisa Android 11+")
            return
        }
        try {
            takeScreenshot(
                Display.DEFAULT_DISPLAY,
                main.looper.asExecutorCompat(),
                object : TakeScreenshotCallback {
                    override fun onSuccess(screenshot: ScreenshotResult) {
                        worker.post {
                            try {
                                val hw = Bitmap.wrapHardwareBuffer(
                                    screenshot.hardwareBuffer,
                                    screenshot.colorSpace,
                                )
                                if (hw == null) {
                                    Log.w(TAG, "bitmap null")
                                    return@post
                                }
                                val soft = hw.copy(Bitmap.Config.ARGB_8888, false)
                                hw.recycle()
                                screenshot.hardwareBuffer.close()

                                val offer = parseFromBitmap(pkg, soft)
                                soft.recycle()
                                main.post {
                                    if (offer != null) {
                                        publishOffer(offer)
                                    } else {
                                        Log.i(TAG, "OCR sem oferta parseável")
                                    }
                                }
                            } catch (e: Exception) {
                                Log.e(TAG, "OCR pipeline", e)
                            } finally {
                                ocrBusy.set(false)
                            }
                        }
                    }

                    override fun onFailure(errorCode: Int) {
                        ocrBusy.set(false)
                        Log.w(TAG, "takeScreenshot fail code=$errorCode")
                    }
                },
            )
        } catch (e: SecurityException) {
            ocrBusy.set(false)
            Log.e(TAG, "screenshot capability missing", e)
        } catch (e: Exception) {
            ocrBusy.set(false)
            Log.e(TAG, "takeScreenshot", e)
        }
    }

    /** Tenta vários crops — Uber/99 mudam a posição do card. */
    private fun parseFromBitmap(pkg: String, full: Bitmap): ParsedOffer? {
        // 0.22 pega o card inteiro (embarque+corrida); 0.50 às vezes corta o km até o passageiro
        val ratios = listOf(0.22f to 1f, 0.32f to 1f, 0.42f to 1f)
        var best: ParsedOffer? = null
        for ((top, bottom) in ratios) {
            val crop = cropRegion(full, top, bottom)
            try {
                NexusAssist.saveScreenshot(this, crop)
                val lines = NexusOcrEngine.readLines(crop, timeoutMs = 2_800)
                val offer = NexusOfferParser.parse(pkg, lines)
                if (offer != null) {
                    Log.i(
                        TAG,
                        "OCR hit crop=$top value=${offer.value} km=${offer.distanceKm} min=${offer.minutes}",
                    )
                    val better = best == null ||
                        NexusOfferParser.completenessScore(offer) >
                            NexusOfferParser.completenessScore(best!!) + 0.05 ||
                        (kotlin.math.abs(
                            NexusOfferParser.completenessScore(offer) -
                                NexusOfferParser.completenessScore(best!!),
                        ) <= 0.05 && offer.value > best!!.value)
                    if (better) best = offer
                } else {
                    Log.d(TAG, "crop miss @$top lines=${lines.take(8)}")
                }
            } finally {
                crop.recycle()
            }
        }
        return best
    }

    private fun cropRegion(full: Bitmap, topRatio: Float, bottomRatio: Float): Bitmap {
        val w = full.width
        val h = full.height
        val top = (h * topRatio).toInt().coerceIn(0, h - 2)
        val bottom = (h * bottomRatio).toInt().coerceIn(top + 1, h)
        return Bitmap.createBitmap(full, 0, top, w, bottom - top)
    }

    private fun publishOffer(offer: ParsedOffer) {
        if (!NexusOfferParser.isPlausible(offer)) {
            Log.w(
                TAG,
                "oferta descartada (implausível) R$${offer.value} ${offer.distanceKm}km ${offer.minutes}min",
            )
            return
        }
        val now = System.currentTimeMillis()
        if (offer.fingerprint == lastFingerprint && now - lastEmitAt < 5_000) {
            // Refresca duração do cartão se a mesma oferta ainda está na tela
            if (overlay.showingOffer) scheduleHide()
            return
        }
        // Não troca um card fresco por outro parse diferente (costuma ser lixo de OCR/mapa)
        if (hasFreshOffer() && offer.fingerprint != lastFingerprint && now - lastEmitAt < 8_000) {
            Log.i(TAG, "ignora parse rival enquanto card fresco: ${offer.fingerprint}")
            return
        }
        lastFingerprint = offer.fingerprint
        lastEmitAt = now

        val verdict = NexusCopilotState.verdict(offer.perKm, offer.perHour, offer.rating)
        Log.i(
            TAG,
            "offer ${offer.appName} R$${offer.value} ${offer.distanceKm}km ${offer.minutes}min " +
                "nota=${offer.rating}" +
                    (if (offer.passengerTrips > 0) " (${offer.passengerTrips} viagens)" else "") +
                    " pick=${offer.pickup} dest=${offer.destination} → $verdict",
        )
        overlay.showOffer(
            appName = offer.appName,
            value = offer.value,
            perKm = offer.perKm,
            perHour = offer.perHour,
            rating = offer.rating,
            profit = offer.profit,
            minutes = offer.minutes,
            distanceKm = offer.distanceKm,
            verdict = verdict,
            appPackage = offer.appPackage,
            passengerTrips = offer.passengerTrips,
        )
        scheduleHide()
        NexusAssist.speakVerdict(this, verdict, offer.perKm, offer.perHour)
        NexusAssist.copyPassengerMessage(this)
        NexusAssist.notifyOffer(
            this,
            offer.appName,
            offer.value,
            offer.perKm,
            verdict,
            offer.pickup,
            offer.destination,
            distanceKm = offer.distanceKm,
            minutes = offer.minutes,
            rating = offer.rating,
            passengerTrips = offer.passengerTrips,
        )
        NexusOfferBus.emit(offer.toMap(verdict))
    }

    private fun ensureForegroundService() {
        // Já rodando — não reinicia (reinício no Samsung causa “falhas contínuas” / limpar cache)
        if (NexusCopilotState.running) {
            try {
                val am = getSystemService(ACTIVITY_SERVICE) as android.app.ActivityManager
                @Suppress("DEPRECATION")
                val alive = am.getRunningServices(30).any {
                    it.service.className == NexusForegroundService::class.java.name
                }
                if (alive) return
            } catch (_: Exception) {
            }
        }
        try {
            val intent = Intent(this, NexusForegroundService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(intent)
            } else {
                startService(intent)
            }
        } catch (e: Exception) {
            Log.e(TAG, "ensureForegroundService failed", e)
        }
    }

    private fun scheduleHide() {
        hideRunnable?.let { main.removeCallbacks(it) }
        val r = Runnable { if (::overlay.isInitialized) overlay.hide() }
        hideRunnable = r
        main.postDelayed(r, NexusCopilotState.overlayDurationMs)
    }

    override fun onInterrupt() {
        if (::overlay.isInitialized) overlay.hide()
    }

    override fun onUnbind(intent: Intent?): Boolean {
        isConnected = false
        if (instance === this) instance = null
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        isConnected = false
        if (instance === this) instance = null
        stopPolling()
        hideRunnable?.let { main.removeCallbacks(it) }
        if (::overlay.isInitialized) overlay.hide()
        workerThread.quitSafely()
        super.onDestroy()
    }

    companion object {
        private const val TAG = "NexusA11y"

        @Volatile
        var isConnected: Boolean = false
            private set

        @Volatile
        var instance: NexusAccessibilityService? = null
            private set

        fun notifyRunningChanged() {
            instance?.applyRunningState()
        }
    }
}

private fun android.os.Looper.asExecutorCompat(): java.util.concurrent.Executor {
    val handler = Handler(this)
    return java.util.concurrent.Executor { command -> handler.post(command) }
}
