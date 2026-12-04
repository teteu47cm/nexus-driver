package com.nexus.nexus_driver.offer

import android.graphics.Bitmap
import android.util.Log
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference

object NexusOcrEngine {
    private const val TAG = "NexusOcr"
    private val recognizer by lazy {
        TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
    }

    /** OCR síncrono com timeout (roda off-main). */
    fun readLines(bitmap: Bitmap, timeoutMs: Long = 4_000): List<String> {
        val image = InputImage.fromBitmap(bitmap, 0)
        val result = AtomicReference<List<String>>(emptyList())
        val latch = CountDownLatch(1)
        recognizer.process(image)
            .addOnSuccessListener { text ->
                val lines = text.textBlocks
                    .flatMap { it.lines }
                    .map { it.text.trim() }
                    .filter { it.isNotEmpty() }
                result.set(lines)
                latch.countDown()
            }
            .addOnFailureListener { e ->
                Log.w(TAG, "OCR fail: ${e.message}")
                latch.countDown()
            }
        latch.await(timeoutMs, TimeUnit.MILLISECONDS)
        val lines = result.get()
        Log.i(TAG, "OCR lines=${lines.size} sample=${lines.take(12)}")
        return lines
    }
}
