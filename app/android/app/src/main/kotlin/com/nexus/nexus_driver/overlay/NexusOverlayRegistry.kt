package com.nexus.nexus_driver.overlay

object NexusOverlayRegistry {
  var manager: NexusOverlayManager? = null

    fun hide() {
        manager?.hide()
    }
}
