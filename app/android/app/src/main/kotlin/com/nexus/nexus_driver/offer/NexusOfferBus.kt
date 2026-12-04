package com.nexus.nexus_driver.offer

import android.os.Handler
import android.os.Looper

object NexusOfferBus {
    private val main = Handler(Looper.getMainLooper())
    @Volatile
    private var sink: ((Map<String, Any>) -> Unit)? = null

    fun setSink(listener: ((Map<String, Any>) -> Unit)?) {
        sink = listener
    }

    fun emit(payload: Map<String, Any>) {
        val s = sink ?: return
        main.post { s(payload) }
    }
}
