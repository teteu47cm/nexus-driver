package com.nexus.nexus_driver.services

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import com.nexus.nexus_driver.NexusCopilotState
import com.nexus.nexus_driver.R
import com.nexus.nexus_driver.camera.NexusCameraRecorder
import com.nexus.nexus_driver.overlay.NexusBubbleRegistry

class NexusCameraService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                NexusCameraRecorder.stop(this)
                NexusBubbleRegistry.refresh()
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
                return START_NOT_STICKY
            }
        }

        if (!hasCameraPermission(this)) {
            Log.w(TAG, "CAMERA permission missing — abort FGS")
            stopSelf()
            return START_NOT_STICKY
        }

        val notification = buildNotification()
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (e: SecurityException) {
            Log.e(TAG, "startForeground camera blocked", e)
            stopSelf()
            return START_NOT_STICKY
        } catch (e: Exception) {
            Log.e(TAG, "startForeground failed", e)
            stopSelf()
            return START_NOT_STICKY
        }

        val front = NexusCopilotState.cameraFront
        val ok = try {
            NexusCameraRecorder.start(this, front = front)
        } catch (e: Exception) {
            Log.e(TAG, "recorder start failed", e)
            false
        }
        NexusBubbleRegistry.refresh()
        if (!ok) {
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
        }
        return START_STICKY
    }

    private fun buildNotification(): Notification {
        val channelId = "nexus_camera"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                channelId,
                "Nexus",
                NotificationManager.IMPORTANCE_MIN,
            ).apply {
                description = "Serviço Nexus"
                setShowBadge(false)
                setSound(null, null)
            }
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
        return NotificationCompat.Builder(this, channelId)
            .setContentTitle("Nexus")
            .setContentText("Serviço ativo")
            .setSmallIcon(R.drawable.ic_nexus_notification)
            .setOngoing(true)
            .setSilent(true)
            .setPriority(NotificationCompat.PRIORITY_MIN)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()
    }

    companion object {
        const val ACTION_STOP = "com.nexus.nexus_driver.STOP_CAMERA"
        private const val NOTIFICATION_ID = 9002
        private const val TAG = "NexusCameraSvc"

        fun hasCameraPermission(context: Context): Boolean {
            return ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.CAMERA,
            ) == PackageManager.PERMISSION_GRANTED
        }

        fun start(context: Context): Boolean {
            if (!hasCameraPermission(context)) {
                Log.w(TAG, "start blocked — no CAMERA permission")
                return false
            }
            val intent = Intent(context, NexusCameraService::class.java)
            return try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
                true
            } catch (e: Exception) {
                Log.e(TAG, "startForegroundService failed", e)
                false
            }
        }

        fun stop(context: Context) {
            val intent = Intent(context, NexusCameraService::class.java).apply {
                action = ACTION_STOP
            }
            try {
                context.startService(intent)
            } catch (e: Exception) {
                Log.e(TAG, "stop failed", e)
            }
        }
    }
}
