package com.nexus.nexus_driver.offer

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.speech.tts.TextToSpeech
import android.util.Log
import androidx.core.app.NotificationCompat
import com.nexus.nexus_driver.MainActivity
import com.nexus.nexus_driver.NexusCopilotState
import com.nexus.nexus_driver.R
import com.nexus.nexus_driver.services.NexusForegroundService
import java.io.File
import java.io.FileOutputStream
import java.util.Locale
import java.util.concurrent.atomic.AtomicBoolean

object NexusAssist {
    private const val TAG = "NexusAssist"
    /** Slot único da última corrida (só usado se o copiloto estiver desligado). */
    private const val NOTIF_LAST_OFFER = 9101
    private const val NOTIF_BILLING = 9201
    private const val CHANNEL_BILLING = "nexus_billing"
    private var tts: TextToSpeech? = null
    private val ttsReady = AtomicBoolean(false)

    @Volatile
    private var lastTitle: String = "Nexus Copiloto"

    @Volatile
    private var lastLine: String = "Monitorando apps de corrida"

    @Volatile
    private var lastCollapsed: String = "Monitorando apps de corrida"

    @Volatile
    private var lastPickup: String? = null

    @Volatile
    private var lastDestination: String? = null

    fun ensureTts(context: Context) {
        if (tts != null) return
        tts = TextToSpeech(context.applicationContext) { status ->
            if (status == TextToSpeech.SUCCESS) {
                tts?.language = Locale("pt", "BR")
                ttsReady.set(true)
            }
        }
    }

    fun speakVerdict(context: Context, verdict: String, perKm: Double, perHour: Double) {
        if (!NexusCopilotState.voiceEnabled) return
        ensureTts(context)
        if (!ttsReady.get()) return
        val label = when (verdict) {
            "good" -> "boa"
            "avg" -> "média"
            else -> "ruim"
        }
        val text = String.format(
            Locale("pt", "BR"),
            "Oferta %s. %.2f reais por quilômetro. %.0f reais por hora.",
            label,
            perKm,
            perHour,
        )
        tts?.speak(text, TextToSpeech.QUEUE_FLUSH, null, "nexus-offer")
    }

    fun copyPassengerMessage(context: Context) {
        if (!NexusCopilotState.passengerMessageEnabled) return
        val msg = NexusCopilotState.passengerMessage.trim()
        if (msg.isEmpty()) return
        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        cm.setPrimaryClip(ClipData.newPlainText("Nexus", msg))
        Log.i(TAG, "passenger message copied")
    }

    fun saveScreenshot(context: Context, bitmap: Bitmap) {
        if (!NexusCopilotState.autoScreenshot) return
        try {
            val dir = File(
                context.getExternalFilesDir(Environment.DIRECTORY_PICTURES),
                "NexusOfertas",
            )
            dir.mkdirs()
            val file = File(dir, "oferta_${System.currentTimeMillis()}.jpg")
            FileOutputStream(file).use { out ->
                bitmap.compress(Bitmap.CompressFormat.JPEG, 88, out)
            }
            MediaScannerConnection.scanFile(context, arrayOf(file.absolutePath), null, null)
            Log.i(TAG, "screenshot saved ${file.absolutePath}")
        } catch (e: Exception) {
            Log.w(TAG, "saveScreenshot", e)
        }
    }

    /** Lembrete de renovação / plano vencido (substitui o anterior). */
    fun notifyBillingReminder(context: Context, title: String, body: String) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (!nm.areNotificationsEnabled()) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            nm.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_BILLING,
                    "Assinatura Nexus",
                    NotificationManager.IMPORTANCE_DEFAULT,
                ).apply {
                    description = "Avisos de plano e renovação"
                },
            )
        }
        val openApp = PendingIntent.getActivity(
            context,
            21,
            Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val n = NotificationCompat.Builder(context, CHANNEL_BILLING)
            .setSmallIcon(R.drawable.ic_nexus_notification)
            .setContentTitle(title.ifBlank { "Renove o Nexus" })
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setContentIntent(openApp)
            .setAutoCancel(true)
            .setOnlyAlertOnce(true)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setCategory(NotificationCompat.CATEGORY_RECOMMENDATION)
            .build()
        nm.notify(NOTIF_BILLING, n)
    }

    /**
     * Uma única notificação na barra: a última corrida.
     * Oferta nova → substitui a anterior (não empilha).
     */
    fun notifyOffer(
        context: Context,
        appName: String,
        value: Double,
        perKm: Double,
        verdict: String,
        pickup: String?,
        destination: String?,
        distanceKm: Double = 0.0,
        minutes: Int = 0,
        rating: Double = 0.0,
        passengerTrips: Int = 0,
    ) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (!nm.areNotificationsEnabled()) {
            Log.w(TAG, "notificações desligadas — última corrida não aparece na barra")
            return
        }

        val label = when (verdict) {
            "good" -> "BOM"
            "avg" -> "MÉDIO"
            else -> "RUIM"
        }
        val locale = Locale("pt", "BR")
        val notaTxt = if (rating >= 4.0) {
            if (passengerTrips > 0) {
                String.format(locale, "%.2f (%d)", rating, passengerTrips)
            } else {
                String.format(locale, "%.2f", rating)
            }
        } else {
            "—"
        }
        // Colapsada: essencial. Expandida: uma métrica por linha.
        val collapsed = buildString {
            append(String.format(locale, "R$ %.2f  ·  %.1f km  ·  %d min", value, distanceKm, minutes))
            if (rating >= 4.0) append(String.format(locale, "  ·  ★ %s", notaTxt))
            append("  ·  $label")
        }
        val expanded = buildString {
            append(String.format(locale, "Valor      R$ %.2f", value))
            append('\n')
            append(String.format(locale, "Distância  %.1f km", distanceKm))
            append('\n')
            append(String.format(locale, "Tempo      %d min", minutes))
            append('\n')
            append(String.format(locale, "R$/km      R$ %.2f", perKm))
            append('\n')
            append(String.format(locale, "Nota       ★ %s", notaTxt))
            append('\n')
            append("Verdito    $label")
            pickup?.takeIf { it.isNotBlank() }?.let {
                append("\n────────────")
                append("\nEmbarque")
                append("\n$it")
            }
            destination?.takeIf { it.isNotBlank() }?.let {
                append("\n────────────")
                append("\nDestino")
                append("\n$it")
            }
        }

        lastTitle = "$appName · $label"
        lastLine = expanded
        lastCollapsed = collapsed
        lastPickup = pickup?.takeIf { it.isNotBlank() }
        lastDestination = destination?.takeIf { it.isNotBlank() }

        // Limpa qualquer slot antigo (evita “ficar todas” na barra)
        clearExtraOfferNotifications(nm)

        // Sempre no mesmo ID do copiloto (9001) quando o motor está on → substitui
        if (NexusCopilotState.running) {
            publishSingle(context, nm, NexusForegroundService.NOTIFICATION_ID, ongoing = true)
        } else {
            publishSingle(context, nm, NOTIF_LAST_OFFER, ongoing = false)
        }
        Log.i(TAG, "notificação única (substitui): $lastTitle | $lastLine")
    }

    fun clearExtraOfferNotifications(nm: NotificationManager) {
        // Remove slots extras / canais velhos — fica só a atual
        for (id in 9100..9115) {
            try {
                nm.cancel(id)
            } catch (_: Exception) {
            }
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            try {
                nm.deleteNotificationChannel("nexus_offers")
                nm.deleteNotificationChannel("nexus_last_offer")
                nm.deleteNotificationChannel("nexus_last_offer_v2")
            } catch (_: Exception) {
            }
        }
    }

    /** Texto atual da última corrida (pra FGS ao reiniciar). */
    fun currentCopilotContent(): Pair<String, String> = lastTitle to lastLine

    private fun publishSingle(
        context: Context,
        nm: NotificationManager,
        notificationId: Int,
        ongoing: Boolean,
    ) {
        val channelId = if (ongoing) "nexus_copilot" else "nexus_last_single"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val existing = nm.getNotificationChannel(channelId)
            if (existing == null) {
                nm.createNotificationChannel(
                    NotificationChannel(
                        channelId,
                        if (ongoing) "Nexus Copiloto" else "Última corrida",
                        if (ongoing) {
                            NotificationManager.IMPORTANCE_LOW
                        } else {
                            NotificationManager.IMPORTANCE_DEFAULT
                        },
                    ).apply {
                        description = "Só a última corrida — histórico no app"
                        setShowBadge(false)
                        setSound(null, null)
                        enableVibration(false)
                    },
                )
            }
        }

        val openApp = PendingIntent.getActivity(
            context,
            1,
            Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra(MainActivity.EXTRA_NEXUS_ACTION, MainActivity.ACTION_OPEN_HISTORY)
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val builder = NotificationCompat.Builder(context, channelId)
            .setSmallIcon(R.drawable.ic_nexus_notification)
            .setContentTitle(lastTitle)
            .setContentText(lastCollapsed)
            .setStyle(
                NotificationCompat.BigTextStyle()
                    .bigText(lastLine)
                    .setBigContentTitle(lastTitle)
                    .setSummaryText("Última corrida"),
            )
            .setContentIntent(openApp)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setAutoCancel(!ongoing)
            .setOngoing(ongoing)
            .setNumber(1)
            .setShowWhen(true)
            .setWhen(System.currentTimeMillis())
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)

        if (ongoing) {
            builder.setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
        }

        // Botões Maps sempre que tiver endereço (embarque / destino)
        lastPickup?.let { pick ->
            builder.addAction(
                0,
                "Embarque Maps",
                mapsPendingIntent(context, requestCode = 3, address = pick),
            )
        }
        lastDestination?.let { dest ->
            builder.addAction(
                0,
                "Destino Maps",
                mapsPendingIntent(context, requestCode = 2, address = dest),
            )
        }

        // Mesmo ID = Android troca o conteúdo; não cria outra
        nm.notify(notificationId, builder.build())
    }

    /** Abre Google Maps na busca do endereço. */
    private fun mapsPendingIntent(
        context: Context,
        requestCode: Int,
        address: String,
    ): PendingIntent {
        val encoded = Uri.encode(address)
        // Preferência: app Google Maps; senão o link https abre no browser/Maps
        val intent = Intent(
            Intent.ACTION_VIEW,
            Uri.parse("https://www.google.com/maps/search/?api=1&query=$encoded"),
        ).apply {
            try {
                setPackage("com.google.android.apps.maps")
                if (resolveActivity(context, this) == null) {
                    setPackage(null)
                }
            } catch (_: Exception) {
                setPackage(null)
            }
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        return PendingIntent.getActivity(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun resolveActivity(context: Context, intent: Intent): Boolean {
        return try {
            context.packageManager.resolveActivity(intent, 0) != null
        } catch (_: Exception) {
            false
        }
    }
}
