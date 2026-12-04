package com.nexus.nexus_driver.services

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import com.nexus.nexus_driver.MainActivity
import com.nexus.nexus_driver.NexusCopilotState
import com.nexus.nexus_driver.R
import com.nexus.nexus_driver.offer.NexusAssist
import com.nexus.nexus_driver.overlay.NexusBubbleRegistry
import com.nexus.nexus_driver.overlay.NexusOverlayRegistry

class NexusForegroundService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopForeground(STOP_FOREGROUND_REMOVE)
                NexusCopilotState.setRunning(this, false)
                NexusOverlayRegistry.hide()
                NexusBubbleRegistry.hide()
                try {
                    getSystemService(NotificationManager::class.java)?.let {
                        NexusAssist.clearExtraOfferNotifications(it)
                    }
                } catch (_: Exception) {
                }
                stopSelf()
                return START_NOT_STICKY
            }
        }
        NexusCopilotState.setRunning(this, true)
        try {
            getSystemService(NotificationManager::class.java)?.let {
                NexusAssist.clearExtraOfferNotifications(it)
            }
        } catch (_: Exception) {
        }
        val notification = buildNotification()
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (e: Exception) {
            // Sem crashar o processo — Samsung interpreta crash como “limpar cache”
            android.util.Log.e("NexusFore", "startForeground failed", e)
            try {
                startForeground(NOTIFICATION_ID, notification)
            } catch (e2: Exception) {
                android.util.Log.e("NexusFore", "startForeground fallback failed", e2)
                stopSelf()
                return START_NOT_STICKY
            }
        }
        if (NexusCopilotState.bubbleEnabled) {
            try {
                NexusBubbleRegistry.show(this)
            } catch (_: Exception) {
            }
        }
        return START_STICKY
    }

    private fun buildNotification(): Notification {
        val channelId = "nexus_copilot"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                channelId,
                "Nexus Copiloto",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "Só a última corrida na barra — histórico no app"
                setShowBadge(false)
                setSound(null, null)
                enableVibration(false)
            }
            val nm = getSystemService(NotificationManager::class.java)
            nm.createNotificationChannel(channel)
        }
        val (title, text) = NexusAssist.currentCopilotContent()
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra(MainActivity.EXTRA_NEXUS_ACTION, MainActivity.ACTION_OPEN_HISTORY)
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        return NotificationCompat.Builder(this, channelId)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setSmallIcon(R.drawable.ic_nexus_notification)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setNumber(1)
            .setContentIntent(open)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()
    }

    companion object {
        const val ACTION_STOP = "com.nexus.nexus_driver.STOP_COPILOT"
        const val NOTIFICATION_ID = 9001
    }
}
