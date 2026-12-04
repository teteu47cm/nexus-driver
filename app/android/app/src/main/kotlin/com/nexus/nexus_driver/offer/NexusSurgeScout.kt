package com.nexus.nexus_driver.offer

import android.accessibilityservice.AccessibilityService
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.accessibility.AccessibilityNodeInfo
import com.nexus.nexus_driver.services.NexusAccessibilityService

/**
 * Automatiza o fluxo aprendido:
 * Preferências → "Uber Por Tempo" → lê pins (dinâmica Black) → opcionalmente restaura.
 *
 * Passivo na leitura; usa a11y só para cliques na UI do Uber Driver.
 */
object NexusSurgeScout {
    private const val TAG = "NexusSurgeScout"
    private const val UBER = "com.ubercab.driver"
    private val main = Handler(Looper.getMainLooper())

    @Volatile
    private var busy = false

    fun readNow(): Map<String, Any> {
        val svc = NexusAccessibilityService.instance
            ?: return mapOf("ok" to false, "error" to "a11y_offline")
        val lines = collectLines(svc)
        val primary = NexusSurgeRadar.extract(lines)
        val pins = NexusSurgeRadar.extractAll(lines)
        return mapOf(
            "ok" to true,
            "mode" to "passive",
            "primary" to (primary?.display ?: ""),
            "amount" to (primary?.amount ?: 0.0),
            "source" to (primary?.source ?: ""),
            "pins" to pins.map { pinMap(it) },
            "lines" to lines.filter {
                it.contains("+R$", ignoreCase = true) ||
                    it.contains("viagem", ignoreCase = true) ||
                    it.contains("dinamic", ignoreCase = true)
            },
            "ts" to System.currentTimeMillis(),
        )
    }

    /**
     * @param productLabel texto do chip (ex. "Uber Por Tempo") — dinâmica Black no mapa
     * @param restore se true, toca de novo no chip para voltar o mix
     */
    fun scanProduct(
        productLabel: String = "Uber Por Tempo",
        restore: Boolean = true,
        onDone: (Map<String, Any>) -> Unit,
    ) {
        if (busy) {
            onDone(mapOf("ok" to false, "error" to "busy"))
            return
        }
        val svc = NexusAccessibilityService.instance
        if (svc == null) {
            onDone(mapOf("ok" to false, "error" to "a11y_offline"))
            return
        }
        busy = true
        val before = readNow()

        fun fail(msg: String) {
            busy = false
            onDone(mapOf("ok" to false, "error" to msg, "before" to before))
        }

        step("open_prefs", 0) {
            if (!clickPrefs(svc)) {
                fail("prefs_not_found")
                return@step
            }
            step("tap_product", 900) {
                if (!clickText(svc, productLabel)) {
                    // tenta fechar e aborta
                    svc.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK)
                    fail("product_not_found:$productLabel")
                    return@step
                }
                step("dismiss_prefs", 900) {
                    svc.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK)
                    step("read_product", 1600) {
                        val product = readNow().toMutableMap()
                        product["mode"] = "product"
                        product["product"] = productLabel
                        product["before"] = before
                        if (!restore) {
                            busy = false
                            emit(product)
                            onDone(product)
                            return@step
                        }
                        step("restore_open_prefs", 400) {
                            if (!clickPrefs(svc)) {
                                busy = false
                                product["restore"] = false
                                emit(product)
                                onDone(product)
                                return@step
                            }
                            step("restore_tap_product", 900) {
                                clickText(svc, productLabel)
                                step("restore_dismiss", 900) {
                                    svc.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK)
                                    step("read_after_restore", 1400) {
                                        val after = readNow()
                                        product["restore"] = true
                                        product["afterRestore"] = after
                                        busy = false
                                        emit(product)
                                        onDone(product)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private fun emit(payload: Map<String, Any>) {
        try {
            val pins = (payload["pins"] as? List<*>) ?: emptyList<Any>()
            NexusOfferBus.emit(
                mapOf(
                    "type" to "surge_scan",
                    "ok" to (payload["ok"] == true),
                    "product" to (payload["product"] ?: ""),
                    "primary" to (payload["primary"] ?: ""),
                    "amount" to (payload["amount"] ?: 0.0),
                    "pins" to pins,
                    "ts" to System.currentTimeMillis(),
                ),
            )
        } catch (e: Exception) {
            Log.w(TAG, "emit", e)
        }
    }

    private fun step(name: String, delayMs: Long, block: () -> Unit) {
        Log.i(TAG, name)
        main.postDelayed(block, delayMs)
    }

    private fun pinMap(r: SurgeReading): Map<String, Any> = mapOf(
        "amount" to (r.amount ?: 0.0),
        "display" to r.display,
        "source" to r.source,
        "label" to r.label,
        "raw" to r.raw,
    )

    private fun collectLines(svc: AccessibilityService): List<String> {
        val root = svc.rootInActiveWindow ?: return emptyList()
        return try {
            NexusOfferParser.collectTexts(root)
        } finally {
            try {
                root.recycle()
            } catch (_: Exception) {
            }
        }
    }

    private fun clickPrefs(svc: AccessibilityService): Boolean {
        // content-desc Preferências / ícone preferences_status_assistant_action_icon
        if (clickDesc(svc, "Preferências")) return true
        if (clickById(svc, "com.ubercab.driver:id/preferences_status_assistant_action_icon")) return true
        if (clickById(svc, "com.ubercab.driver:id/status_assistant_action_container")) return true
        return false
    }

    private fun clickText(svc: AccessibilityService, label: String): Boolean {
        val root = svc.rootInActiveWindow ?: return false
        return try {
            val want = norm(label)
            val node = findFirst(root) { n ->
                val t = norm(n.text?.toString() ?: "")
                val d = norm(n.contentDescription?.toString() ?: "")
                t == want || t.contains(want) || d == want || d.contains(want)
            } ?: return false
            clickNode(node)
        } finally {
            try {
                root.recycle()
            } catch (_: Exception) {
            }
        }
    }

    private fun clickDesc(svc: AccessibilityService, desc: String): Boolean {
        val root = svc.rootInActiveWindow ?: return false
        return try {
            val want = norm(desc)
            val node = findFirst(root) { n ->
                norm(n.contentDescription?.toString() ?: "") == want
            } ?: return false
            clickNode(node)
        } finally {
            try {
                root.recycle()
            } catch (_: Exception) {
            }
        }
    }

    private fun clickById(svc: AccessibilityService, viewId: String): Boolean {
        val root = svc.rootInActiveWindow ?: return false
        return try {
            val list = root.findAccessibilityNodeInfosByViewId(viewId)
            if (list.isNullOrEmpty()) return false
            val ok = clickNode(list[0])
            list.forEach {
                try {
                    it.recycle()
                } catch (_: Exception) {
                }
            }
            ok
        } finally {
            try {
                root.recycle()
            } catch (_: Exception) {
            }
        }
    }

    private fun clickNode(node: AccessibilityNodeInfo): Boolean {
        var cur: AccessibilityNodeInfo? = node
        var depth = 0
        while (cur != null && depth < 8) {
            if (cur.isClickable) {
                val ok = cur.performAction(AccessibilityNodeInfo.ACTION_CLICK)
                Log.i(TAG, "click ok=$ok text=${cur.text} desc=${cur.contentDescription}")
                return ok
            }
            val parent = cur.parent
            if (cur !== node) {
                try {
                    cur.recycle()
                } catch (_: Exception) {
                }
            }
            cur = parent
            depth++
        }
        // fallback: gesture via bounds center is harder; try ACTION_FOCUS + click
        val args = Bundle()
        return node.performAction(AccessibilityNodeInfo.ACTION_CLICK, args)
    }

    private fun findFirst(
        root: AccessibilityNodeInfo,
        pred: (AccessibilityNodeInfo) -> Boolean,
    ): AccessibilityNodeInfo? {
        if (pred(root)) return root
        for (i in 0 until root.childCount) {
            val c = root.getChild(i) ?: continue
            val found = findFirst(c, pred)
            if (found != null) {
                if (found !== c) {
                    try {
                        c.recycle()
                    } catch (_: Exception) {
                    }
                }
                return found
            }
            try {
                c.recycle()
            } catch (_: Exception) {
            }
        }
        return null
    }

    private fun norm(s: String): String =
        s.replace('\u00a0', ' ')
            .replace('\u202f', ' ')
            .replace(Regex("\\s+"), " ")
            .trim()
            .lowercase()
}
