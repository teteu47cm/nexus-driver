package com.nexus.nexus_driver.overlay

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.graphics.PixelFormat
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.view.Gravity
import android.view.LayoutInflater
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import com.nexus.nexus_driver.MainActivity
import com.nexus.nexus_driver.NexusCopilotState
import com.nexus.nexus_driver.R
import com.nexus.nexus_driver.camera.NexusCameraRecorder
import com.nexus.nexus_driver.services.NexusCameraService
import kotlin.math.abs

/**
 * Botão flutuante N — menu grande + confirmação se faltar permissão.
 */
class NexusShortcutBubble(private val context: Context) {
    private val windowManager =
        context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    private var root: View? = null
    private var menu: LinearLayout? = null
    private var permPanel: LinearLayout? = null
    private var permTitle: TextView? = null
    private var permMsg: TextView? = null
    private var btn: FrameLayout? = null
    private var label: TextView? = null
    private var recordLabel: TextView? = null
    private var params: WindowManager.LayoutParams? = null
    private var pendingPermAction: (() -> Unit)? = null

    fun show() {
        if (!Settings.canDrawOverlays(context)) return
        if (root != null) {
            refreshRecordUi()
            return
        }
        val view = LayoutInflater.from(context).inflate(R.layout.nexus_shortcut_bubble, null)
        root = view
        menu = view.findViewById(R.id.nexus_bubble_menu)
        permPanel = view.findViewById(R.id.nexus_bubble_perm)
        permTitle = view.findViewById(R.id.nexus_bubble_perm_title)
        permMsg = view.findViewById(R.id.nexus_bubble_perm_msg)
        btn = view.findViewById(R.id.nexus_bubble_btn)
        label = view.findViewById(R.id.nexus_bubble_label)
        recordLabel = view.findViewById(R.id.nexus_bubble_record)

        view.findViewById<TextView>(R.id.nexus_bubble_open).setOnClickListener {
            closeMenu()
            openApp()
        }
        view.findViewById<TextView>(R.id.nexus_bubble_close_menu).setOnClickListener {
            closeMenu()
        }
        recordLabel?.setOnClickListener { toggleRecord() }

        view.findViewById<TextView>(R.id.nexus_bubble_perm_yes).setOnClickListener {
            val action = pendingPermAction
            hidePermPrompt()
            action?.invoke()
        }
        view.findViewById<TextView>(R.id.nexus_bubble_perm_no).setOnClickListener {
            hidePermPrompt()
            Toast.makeText(context, "Ok — nada foi alterado", Toast.LENGTH_SHORT).show()
        }

        setupDrag(btn!!)

        val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }
        val lp = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            type,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = context.resources.displayMetrics.widthPixels - dp(84)
            y = context.resources.displayMetrics.heightPixels / 3
        }
        params = lp
        windowManager.addView(view, lp)
        refreshRecordUi()
    }

    fun hide() {
        closeMenu()
        hidePermPrompt()
        val view = root ?: return
        try {
            windowManager.removeView(view)
        } catch (_: Exception) {
        }
        root = null
        menu = null
        permPanel = null
        permTitle = null
        permMsg = null
        btn = null
        label = null
        recordLabel = null
        params = null
        pendingPermAction = null
    }

    fun refreshRecordUi() {
        val recording = NexusCameraRecorder.isRecording
        recordLabel?.text = if (recording) "Parar gravação" else "Gravar câmera"
        label?.alpha = if (recording) 0.55f else 1f
    }

    private fun toggleRecord() {
        if (NexusCameraRecorder.isRecording) {
            NexusCameraService.stop(context)
            Toast.makeText(context, "Vídeo salvo em Filmes/NexusDriver", Toast.LENGTH_SHORT).show()
            closeMenu()
            refreshRecordUi()
            return
        }

        if (!NexusCopilotState.entitled) {
            Toast.makeText(
                context,
                "Sem plano ativo — assine para gravar",
                Toast.LENGTH_LONG,
            ).show()
            closeMenu()
            return
        }

        closeMenu()

        if (!NexusCameraService.hasCameraPermission(context)) {
            askPermission(
                title = "Falta permissão de câmera",
                message = "Pra gravar precisa liberar a câmera. Deseja ativar agora?",
            ) {
                openCameraPermission()
            }
            return
        }

        if (!NexusCameraService.start(context)) {
            askPermission(
                title = "Não deu pra gravar",
                message = "A câmera pode estar bloqueada. Quer abrir as permissões do Nexus?",
            ) {
                openAppDetailsSettings()
            }
            return
        }

        Toast.makeText(context, "Gravação iniciada", Toast.LENGTH_SHORT).show()
        refreshRecordUi()
    }

    private fun askPermission(title: String, message: String, onYes: () -> Unit) {
        pendingPermAction = onYes
        permTitle?.text = title
        permMsg?.text = message
        menu?.visibility = View.GONE
        permPanel?.visibility = View.VISIBLE
    }

    private fun hidePermPrompt() {
        pendingPermAction = null
        permPanel?.visibility = View.GONE
    }

    /** Abre o Nexus pedindo a permissão de câmera na hora. */
    private fun openCameraPermission() {
        val intent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            putExtra(MainActivity.EXTRA_NEXUS_ACTION, MainActivity.ACTION_REQUEST_CAMERA)
        }
        context.startActivity(intent)
    }

    private fun openAppDetailsSettings() {
        val intent = Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.parse("package:${context.packageName}"),
        ).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        try {
            context.startActivity(intent)
        } catch (_: Exception) {
            openApp()
        }
    }

    private fun openApp() {
        val intent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        context.startActivity(intent)
    }

    private fun closeMenu() {
        menu?.visibility = View.GONE
    }

    private fun toggleMenu() {
        hidePermPrompt()
        val m = menu ?: return
        m.visibility = if (m.visibility == View.VISIBLE) View.GONE else View.VISIBLE
        refreshRecordUi()
    }

    @SuppressLint("ClickableViewAccessibility")
    private fun setupDrag(target: View) {
        var downX = 0f
        var downY = 0f
        var startX = 0
        var startY = 0
        var moved = false
        target.setOnTouchListener { _, event ->
            val lp = params ?: return@setOnTouchListener false
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    downX = event.rawX
                    downY = event.rawY
                    startX = lp.x
                    startY = lp.y
                    moved = false
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = (event.rawX - downX).toInt()
                    val dy = (event.rawY - downY).toInt()
                    if (abs(dx) > 10 || abs(dy) > 10) moved = true
                    lp.x = startX + dx
                    lp.y = startY + dy
                    try {
                        windowManager.updateViewLayout(root, lp)
                    } catch (_: Exception) {
                    }
                    true
                }
                MotionEvent.ACTION_UP -> {
                    if (!moved) toggleMenu()
                    true
                }
                else -> false
            }
        }
    }

    private fun dp(v: Int): Int =
        (v * context.resources.displayMetrics.density).toInt()
}

object NexusBubbleRegistry {
    @Volatile
    var bubble: NexusShortcutBubble? = null

    fun show(context: Context) {
        val appCtx = context.applicationContext
        val b = bubble ?: NexusShortcutBubble(appCtx).also { bubble = it }
        b.show()
    }

    fun hide() {
        bubble?.hide()
        bubble = null
    }

    fun refresh() {
        bubble?.refreshRecordUi()
    }
}
