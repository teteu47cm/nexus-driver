package com.nexus.nexus_driver

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import android.widget.Toast
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        NexusCopilotState.load(this)
        NexusNativePlugin.register(flutterEngine, this)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        maybeAskNotifications()
        handleNexusAction(intent)
    }

    private fun maybeAskNotifications() {
        if (android.os.Build.VERSION.SDK_INT < android.os.Build.VERSION_CODES.TIRAMISU) return
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        ActivityCompat.requestPermissions(
            this,
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            REQ_NOTIFICATIONS,
        )
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleNexusAction(intent)
    }

    private fun handleNexusAction(intent: Intent?) {
        when (intent?.getStringExtra(EXTRA_NEXUS_ACTION)) {
            ACTION_REQUEST_CAMERA -> {
                if (ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) ==
                    PackageManager.PERMISSION_GRANTED
                ) {
                    Toast.makeText(this, "Câmera já liberada — pode gravar pelo N", Toast.LENGTH_SHORT)
                        .show()
                } else {
                    Toast.makeText(this, "Permita a câmera na próxima tela", Toast.LENGTH_SHORT).show()
                    ActivityCompat.requestPermissions(
                        this,
                        arrayOf(Manifest.permission.CAMERA),
                        REQ_CAMERA,
                    )
                }
            }
            ACTION_OPEN_HISTORY -> {
                NexusNativePlugin.openHistory()
            }
        }
        intent?.removeExtra(EXTRA_NEXUS_ACTION)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_CAMERA) {
            val ok = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            Toast.makeText(
                this,
                if (ok) "Câmera liberada — use o botão N pra gravar"
                else "Câmera negada — ative em Configurações do app se quiser gravar",
                Toast.LENGTH_LONG,
            ).show()
        }
    }

    companion object {
        const val EXTRA_NEXUS_ACTION = "nexus_action"
        const val ACTION_REQUEST_CAMERA = "request_camera"
        const val ACTION_OPEN_HISTORY = "open_history"
        private const val REQ_CAMERA = 4401
        private const val REQ_NOTIFICATIONS = 4402
    }
}
