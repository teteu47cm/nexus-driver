package com.nexus.nexus_driver.camera

import android.Manifest
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.SurfaceTexture
import android.hardware.camera2.CameraCaptureSession
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraDevice
import android.hardware.camera2.CameraManager
import android.hardware.camera2.CaptureRequest
import android.media.MediaRecorder
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.HandlerThread
import android.provider.MediaStore
import android.util.Log
import android.util.Size
import android.view.Surface
import androidx.core.content.ContextCompat
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Gravação sem preview na tela da corrida.
 * O Android pode ainda mostrar o ponto verde do sistema (não dá pra ocultar).
 * Vídeo vai para Filmes/NexusDriver.
 */
object NexusCameraRecorder {
    private const val TAG = "NexusCam"

    @Volatile
    var isRecording: Boolean = false
        private set

    private val starting = AtomicBoolean(false)
    private var cameraDevice: CameraDevice? = null
    private var session: CameraCaptureSession? = null
    private var recorder: MediaRecorder? = null
    private var dummyTexture: SurfaceTexture? = null
    private var outputFile: File? = null
    private var thread: HandlerThread? = null
    private var handler: Handler? = null

    fun start(context: Context, front: Boolean = true): Boolean {
        if (isRecording || !starting.compareAndSet(false, true)) return isRecording
        val appCtx = context.applicationContext
        return try {
            if (ContextCompat.checkSelfPermission(appCtx, Manifest.permission.CAMERA)
                != PackageManager.PERMISSION_GRANTED
            ) {
                Log.w(TAG, "CAMERA permission missing")
                starting.set(false)
                return false
            }
            ensureThread()
            val file = createOutputFile(appCtx)
            outputFile = file
            val camId = pickCameraId(appCtx, front) ?: run {
                starting.set(false)
                return false
            }
            val mgr = appCtx.getSystemService(Context.CAMERA_SERVICE) as CameraManager
            val size = chooseSize(mgr, camId)
            val mediaRecorder = buildRecorder(appCtx, file, size)
            recorder = mediaRecorder
            val recorderSurface = mediaRecorder.surface
            dummyTexture = SurfaceTexture(0).apply {
                setDefaultBufferSize(size.width, size.height)
            }
            val previewSurface = Surface(dummyTexture)

            mgr.openCamera(
                camId,
                object : CameraDevice.StateCallback() {
                    override fun onOpened(camera: CameraDevice) {
                        cameraDevice = camera
                        try {
                            @Suppress("DEPRECATION")
                            camera.createCaptureSession(
                                listOf(previewSurface, recorderSurface),
                                object : CameraCaptureSession.StateCallback() {
                                    override fun onConfigured(s: CameraCaptureSession) {
                                        session = s
                                        val req = camera.createCaptureRequest(
                                            CameraDevice.TEMPLATE_RECORD,
                                        ).apply {
                                            addTarget(previewSurface)
                                            addTarget(recorderSurface)
                                            set(
                                                CaptureRequest.CONTROL_MODE,
                                                CaptureRequest.CONTROL_MODE_AUTO,
                                            )
                                        }.build()
                                        s.setRepeatingRequest(req, null, handler)
                                        mediaRecorder.start()
                                        isRecording = true
                                        starting.set(false)
                                        Log.i(TAG, "recording → ${file.absolutePath}")
                                    }

                                    override fun onConfigureFailed(s: CameraCaptureSession) {
                                        Log.e(TAG, "session configure failed")
                                        stopInternal(appCtx, save = false)
                                    }
                                },
                                handler,
                            )
                        } catch (e: Exception) {
                            Log.e(TAG, "createCaptureSession", e)
                            stopInternal(appCtx, save = false)
                        }
                    }

                    override fun onDisconnected(camera: CameraDevice) {
                        stopInternal(appCtx, save = false)
                    }

                    override fun onError(camera: CameraDevice, error: Int) {
                        Log.e(TAG, "camera error $error")
                        stopInternal(appCtx, save = false)
                    }
                },
                handler,
            )
            true
        } catch (e: Exception) {
            Log.e(TAG, "start failed", e)
            stopInternal(appCtx, save = false)
            false
        }
    }

    fun stop(context: Context): String? = stopInternal(context.applicationContext, save = true)

    private fun stopInternal(context: Context, save: Boolean): String? {
        var path: String? = null
        try {
            if (isRecording) {
                try {
                    recorder?.stop()
                } catch (_: Exception) {
                }
            }
            try {
                recorder?.reset()
                recorder?.release()
            } catch (_: Exception) {
            }
            recorder = null
            try {
                session?.close()
            } catch (_: Exception) {
            }
            session = null
            try {
                cameraDevice?.close()
            } catch (_: Exception) {
            }
            cameraDevice = null
            try {
                dummyTexture?.release()
            } catch (_: Exception) {
            }
            dummyTexture = null

            val file = outputFile
            outputFile = null
            if (save && file != null && file.exists() && file.length() > 0) {
                path = publishToGallery(context, file) ?: file.absolutePath
            } else {
                file?.delete()
            }
        } finally {
            isRecording = false
            starting.set(false)
            try {
                thread?.quitSafely()
            } catch (_: Exception) {
            }
            thread = null
            handler = null
        }
        return path
    }

    private fun ensureThread() {
        if (thread != null) return
        thread = HandlerThread("nexus-cam").also { it.start() }
        handler = Handler(thread!!.looper)
    }

    private fun pickCameraId(context: Context, front: Boolean): String? {
        val mgr = context.getSystemService(Context.CAMERA_SERVICE) as CameraManager
        val want = if (front) {
            CameraCharacteristics.LENS_FACING_FRONT
        } else {
            CameraCharacteristics.LENS_FACING_BACK
        }
        for (id in mgr.cameraIdList) {
            val facing = mgr.getCameraCharacteristics(id)
                .get(CameraCharacteristics.LENS_FACING)
            if (facing == want) return id
        }
        return mgr.cameraIdList.firstOrNull()
    }

    private fun chooseSize(mgr: CameraManager, cameraId: String): Size {
        val map = mgr.getCameraCharacteristics(cameraId)
            .get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP)
            ?: return Size(1280, 720)
        val sizes = map.getOutputSizes(MediaRecorder::class.java) ?: return Size(1280, 720)
        return sizes
            .filter { it.width <= 1280 && it.height <= 720 }
            .maxByOrNull { it.width * it.height }
            ?: sizes.minByOrNull { kotlin.math.abs(it.width * it.height - 1280 * 720) }
            ?: Size(1280, 720)
    }

    private fun buildRecorder(context: Context, file: File, size: Size): MediaRecorder {
        val mr = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            MediaRecorder(context)
        } else {
            @Suppress("DEPRECATION")
            MediaRecorder()
        }
        // Sem áudio = menos permissão e sem “cara de escuta”
        mr.setVideoSource(MediaRecorder.VideoSource.SURFACE)
        mr.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
        mr.setOutputFile(file.absolutePath)
        mr.setVideoEncodingBitRate(2_500_000)
        mr.setVideoFrameRate(24)
        mr.setVideoSize(size.width, size.height)
        mr.setVideoEncoder(MediaRecorder.VideoEncoder.H264)
        mr.prepare()
        return mr
    }

    private fun createOutputFile(context: Context): File {
        val dir = File(
            context.getExternalFilesDir(Environment.DIRECTORY_MOVIES),
            "NexusDriver",
        )
        if (!dir.exists()) dir.mkdirs()
        val name = SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(Date())
        return File(dir, "nexus_$name.mp4")
    }

    private fun publishToGallery(context: Context, file: File): String? {
        return try {
            val values = ContentValues().apply {
                put(MediaStore.Video.Media.DISPLAY_NAME, file.name)
                put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
                put(MediaStore.Video.Media.DATE_ADDED, System.currentTimeMillis() / 1000)
                put(MediaStore.Video.Media.DATE_TAKEN, System.currentTimeMillis())
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    put(MediaStore.Video.Media.RELATIVE_PATH, "Movies/NexusDriver")
                    put(MediaStore.Video.Media.IS_PENDING, 1)
                }
            }
            val resolver = context.contentResolver
            val uri = resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values)
                ?: return file.absolutePath
            resolver.openOutputStream(uri)?.use { out ->
                file.inputStream().use { input -> input.copyTo(out) }
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                values.clear()
                values.put(MediaStore.Video.Media.IS_PENDING, 0)
                resolver.update(uri, values, null, null)
            }
            uri.toString()
        } catch (e: Exception) {
            Log.e(TAG, "publish gallery", e)
            file.absolutePath
        }
    }

    fun listLocalVideos(context: Context): List<String> {
        val dir = File(
            context.getExternalFilesDir(Environment.DIRECTORY_MOVIES),
            "NexusDriver",
        )
        if (!dir.exists()) return emptyList()
        return dir.listFiles()
            ?.filter { it.extension.equals("mp4", true) }
            ?.sortedByDescending { it.lastModified() }
            ?.map { it.absolutePath }
            ?: emptyList()
    }
}
