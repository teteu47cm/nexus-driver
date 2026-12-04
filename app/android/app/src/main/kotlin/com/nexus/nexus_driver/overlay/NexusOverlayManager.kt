package com.nexus.nexus_driver.overlay

import android.content.Context
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.util.TypedValue
import android.view.Gravity
import android.view.LayoutInflater
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.content.res.ResourcesCompat
import com.nexus.nexus_driver.NexusCopilotState
import com.nexus.nexus_driver.R
import java.util.Locale

/**
 * Card de cálculo espelhando o GigU CDG (live_0065 / cdg_card_*_layout):
 * borda do semáforo, Lato, colunas centro ou lista compacta left/right,
 * logo do app + 0h20m · 14.2km no rodapé.
 */
class NexusOverlayManager(private val context: Context) {
    private val windowManager =
        context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    private var barView: View? = null
    private var rootView: FrameLayout? = null
    private var innerView: LinearLayout? = null
    private var titleView: TextView? = null
    private var metricsRow: LinearLayout? = null
    private var footerLogo: ImageView? = null
    private var footerTime: TextView? = null
    private var footerDistance: TextView? = null
    private var footerSep: TextView? = null

    private val latoBlack: Typeface by lazy {
        ResourcesCompat.getFont(context, R.font.lato_black) ?: Typeface.DEFAULT_BOLD
    }
    private val latoRegular: Typeface by lazy {
        ResourcesCompat.getFont(context, R.font.lato_regular) ?: Typeface.DEFAULT
    }

    @Volatile
    var showingOffer: Boolean = false
        private set

    fun show(message: String = "NEXUS") {
        if (!NexusCopilotState.overlayEnabled) return
        ensureView()
        showingOffer = false
        titleView?.visibility = View.VISIBLE
        titleView?.text = message
        metricsRow?.removeAllViews()
        footerTime?.text = ""
        footerDistance?.text = ""
        footerSep?.visibility = View.GONE
        footerLogo?.visibility = View.GONE
        applyChrome(Color.parseColor("#3D8BFF"))
    }

    fun showOffer(
        appName: String,
        value: Double,
        perKm: Double,
        perHour: Double,
        rating: Double,
        profit: Double,
        minutes: Int,
        distanceKm: Double,
        verdict: String,
        appPackage: String = "",
        passengerTrips: Int = 0,
    ) {
        if (!NexusCopilotState.overlayEnabled) return
        ensureView()
        showingOffer = true
        val color = verdictColor(verdict)
        titleView?.visibility = View.GONE
        fillMetrics(value, perKm, perHour, rating, profit, minutes, distanceKm, verdict, passengerTrips)
        val h = minutes / 60
        val m = minutes % 60
        footerTime?.text = if (h > 0) "${h}h${m}m" else "0h${m}m"
        footerDistance?.text = String.format(Locale.US, "%.1fkm", distanceKm)
        footerSep?.text = "·"
        footerSep?.visibility = View.VISIBLE
        bindFooterLogo(appPackage, appName)
        applyChrome(color)
        applyTextTheme()
    }

    fun hide() {
        val view = barView ?: return
        showingOffer = false
        try {
            windowManager.removeView(view)
        } catch (_: Exception) {
        }
        clearRefs()
    }

    fun update(message: String) {
        if (barView == null) show(message) else {
            showingOffer = false
            titleView?.visibility = View.VISIBLE
            titleView?.text = message
            metricsRow?.removeAllViews()
            footerSep?.visibility = View.GONE
            footerLogo?.visibility = View.GONE
            applyChrome(Color.parseColor("#3D8BFF"))
        }
    }

    private fun isSideLayout(): Boolean {
        val pos = NexusCopilotState.overlayPosition
        return pos == "left" || pos == "right"
    }

    private data class MetricSpec(
        val label: String,
        val value: String,
        val unit: String,
        val barColor: Int,
    )

    private fun fillMetrics(
        value: Double,
        perKm: Double,
        perHour: Double,
        rating: Double,
        profit: Double,
        minutes: Int,
        distanceKm: Double,
        verdict: String,
        passengerTrips: Int = 0,
    ) {
        val row = metricsRow ?: return
        row.removeAllViews()
        row.orientation = if (isSideLayout()) LinearLayout.VERTICAL else LinearLayout.HORIZONTAL

        val order = NexusCopilotState.metricsCsv.split(',')
            .map { it.trim() }
            .filter { it.isNotEmpty() }
        val locale = Locale("pt", "BR")
        val specs = mutableListOf<MetricSpec>()

        fun add(label: String, text: String, unit: String, barColor: Int) {
            specs += MetricSpec(label, text, unit, barColor)
        }

        for (key in order) {
            when (key) {
                "value" -> add("Valor", String.format(locale, "%.2f", value), "R$", verdictColor(verdict))
                "perKm" -> add(
                    "R$/Km",
                    String.format(locale, "%.2f", perKm),
                    "/km",
                    metricBarColor(perKm, NexusCopilotState.badPerKm, NexusCopilotState.goodPerKm),
                )
                "perHour" -> add(
                    "R$/Hora",
                    String.format(locale, "%.2f", perHour),
                    "/hr",
                    metricBarColor(perHour, NexusCopilotState.badPerHour, NexusCopilotState.goodPerHour),
                )
                "rating" -> if (rating > 0) {
                    val notaTxt = if (passengerTrips > 0) {
                        String.format(locale, "%.2f (%d)", rating, passengerTrips)
                    } else {
                        String.format(locale, "%.2f", rating)
                    }
                    add(
                        "Nota",
                        notaTxt,
                        "",
                        metricBarColor(rating, NexusCopilotState.badRating, NexusCopilotState.goodRating),
                    )
                }
                "profit" -> add(
                    "Lucro",
                    String.format(locale, "%.2f", profit),
                    "R$",
                    metricBarColor(profit, 20.0, 30.0),
                )
                "perMin" -> if (minutes > 0) {
                    add(
                        "R$/min",
                        String.format(locale, "%.2f", value / minutes.coerceAtLeast(1)),
                        "/min",
                        verdictColor(verdict),
                    )
                }
                "profitPct" -> if (value > 0) {
                    add(
                        "Lucro %",
                        String.format(locale, "%.0f", (profit / value) * 100.0),
                        "%",
                        verdictColor(verdict),
                    )
                }
                "profitHour" -> if (minutes > 0) {
                    add(
                        "Lucro/h",
                        String.format(locale, "%.0f", (profit / minutes.coerceAtLeast(1)) * 60.0),
                        "/hr",
                        verdictColor(verdict),
                    )
                }
                "time" -> add("Tempo", "$minutes", "min", verdictColor(verdict))
                "distance" -> add(
                    "Km",
                    String.format(locale, "%.1f", distanceKm),
                    "km",
                    verdictColor(verdict),
                )
            }
        }

        for (spec in specs) {
            row.addView(
                if (isSideLayout()) metricSideRow(spec) else metricCenterColumn(spec),
            )
        }
    }

    /** Coluna GigU centro: label em cima + barrinha + valor. */
    private fun metricCenterColumn(spec: MetricSpec): LinearLayout {
        val scale = fontScale()
        val col = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            )
        }
        val labelView = TextView(context).apply {
            text = spec.label
            setTextColor(labelColor())
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f * scale)
            typeface = latoRegular
            setPadding(0, 0, 0, dp(3))
        }
        val valueRow = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val bar = View(context).apply {
            layoutParams = LinearLayout.LayoutParams(dp(6), sp(30)).apply {
                marginEnd = dp(5)
            }
            background = GradientDrawable().apply {
                setColor(spec.barColor)
                cornerRadius = dp(2).toFloat()
            }
        }
        val valueView = TextView(context).apply {
            text = spec.value
            setTextColor(valueColor())
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 22f * scale)
            typeface = latoBlack
            maxLines = 1
            setPadding(0, 0, dp(16), 0)
        }
        valueRow.addView(bar)
        valueRow.addView(valueView)
        col.addView(labelView)
        col.addView(valueRow)
        return col
    }

    /** Linha GigU left/right: barrinha + valor + unidade. */
    private fun metricSideRow(spec: MetricSpec): LinearLayout {
        val scale = fontScale()
        val row = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply { bottomMargin = dp(4) }
        }
        val bar = View(context).apply {
            layoutParams = LinearLayout.LayoutParams(dp(6), sp(28))
            background = GradientDrawable().apply {
                setColor(spec.barColor)
                cornerRadius = dp(2).toFloat()
            }
        }
        val valueView = TextView(context).apply {
            text = spec.value
            setTextColor(valueColor())
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 19f * scale)
            typeface = latoBlack
            setPadding(dp(6), 0, 0, 0)
        }
        row.addView(bar)
        row.addView(valueView)
        if (spec.unit.isNotEmpty()) {
            row.addView(
                TextView(context).apply {
                    text = spec.unit
                    setTextColor(labelColor())
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f * scale)
                    typeface = latoRegular
                    setPadding(dp(4), dp(5), 0, 0)
                },
            )
        }
        return row
    }

    private fun bindFooterLogo(appPackage: String, appName: String) {
        val logo = footerLogo ?: return
        val pkg = appPackage.ifBlank {
            when {
                appName.contains("99", ignoreCase = true) -> "com.app99.driver"
                appName.contains("Uber", ignoreCase = true) -> "com.ubercab.driver"
                else -> ""
            }
        }
        if (pkg.isBlank()) {
            logo.visibility = View.GONE
            return
        }
        try {
            logo.setImageDrawable(context.packageManager.getApplicationIcon(pkg))
            logo.visibility = View.VISIBLE
        } catch (_: Exception) {
            logo.visibility = View.GONE
        }
    }

    private fun fontScale(): Float {
        val size = when (NexusCopilotState.floatingSize) {
            "pequeno" -> 1.0f
            "medio" -> 1.12f
            else -> 1.28f // grande — card mais legível
        }
        val slider = (NexusCopilotState.overlayFontSize / 13f).coerceIn(0.9f, 1.5f)
        return size * slider
    }

    private fun metricBarColor(value: Double, bad: Double, good: Double): Int {
        return when {
            value >= good -> Color.parseColor("#1DBF4E")
            value >= bad -> Color.parseColor("#FFD200")
            else -> Color.parseColor("#EA3528")
        }
    }

    private fun verdictColor(verdict: String): Int {
        if (NexusCopilotState.colorBlind) {
            return when (verdict) {
                "good" -> Color.parseColor("#469DDE")
                "avg" -> Color.parseColor("#FDCB67")
                else -> Color.parseColor("#EA5E55")
            }
        }
        return when (verdict) {
            "good" -> Color.parseColor("#1DBF4E")
            "avg" -> Color.parseColor("#FFD200")
            else -> Color.parseColor("#EA3528")
        }
    }

    private fun ensureView() {
        if (barView != null) {
            try {
                windowManager.updateViewLayout(barView, buildParams())
            } catch (_: Exception) {
            }
            applyTextTheme()
            return
        }
        val view = LayoutInflater.from(context).inflate(R.layout.nexus_overlay_bar, null)
        rootView = view.findViewById(R.id.nexus_overlay_root)
        innerView = view.findViewById(R.id.nexus_overlay_inner)
        titleView = view.findViewById(R.id.nexus_overlay_title)
        metricsRow = view.findViewById(R.id.nexus_overlay_metrics_row)
        footerLogo = view.findViewById(R.id.nexus_overlay_footer_logo)
        footerTime = view.findViewById(R.id.nexus_overlay_footer_time)
        footerDistance = view.findViewById(R.id.nexus_overlay_footer_distance)
        footerSep = view.findViewById(R.id.nexus_overlay_footer_sep)
        windowManager.addView(view, buildParams())
        barView = view
        applyTextTheme()
    }

    private fun applyChrome(color: Int) {
        rootView?.background = GradientDrawable().apply {
            setColor(color)
            cornerRadius = dp(12).toFloat()
        }
        innerView?.background = GradientDrawable().apply {
            setColor(cardBg())
            cornerRadius = dp(10).toFloat()
        }
        rootView?.setPadding(dp(5), dp(7), dp(5), dp(7))
        innerView?.setPadding(dp(14), dp(11), dp(14), dp(6))
        rootView?.alpha = NexusCopilotState.overlayOpacity
    }

    private fun applyTextTheme() {
        val scale = fontScale()
        titleView?.apply {
            setTextColor(valueColor())
            typeface = latoBlack
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f * scale)
        }
        footerTime?.apply {
            setTextColor(valueColor())
            typeface = latoBlack
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f * scale)
        }
        footerDistance?.apply {
            setTextColor(valueColor())
            typeface = latoBlack
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f * scale)
        }
        footerSep?.apply {
            setTextColor(labelColor())
            typeface = latoRegular
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 26f * scale)
        }
        footerLogo?.layoutParams = footerLogo?.layoutParams?.apply {
            width = dp(22)
            height = dp(22)
        }
    }

    private fun cardBg(): Int = when (NexusCopilotState.overlayTheme) {
        "claro" -> Color.parseColor("#FFFFFF")
        else -> Color.parseColor("#000000")
    }

    private fun valueColor(): Int = when (NexusCopilotState.overlayTheme) {
        "claro" -> Color.parseColor("#000000")
        else -> Color.parseColor("#FFFFFF")
    }

    private fun labelColor(): Int = Color.parseColor("#8E8E8E")

    private fun buildParams(): WindowManager.LayoutParams {
        val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }
        val gravity = when (NexusCopilotState.overlayPosition) {
            "left" -> Gravity.TOP or Gravity.START
            "right" -> Gravity.TOP or Gravity.END
            "center" -> Gravity.TOP or Gravity.CENTER_HORIZONTAL
            else -> Gravity.TOP or Gravity.CENTER_HORIZONTAL
        }
        return WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            type,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE,
            PixelFormat.TRANSLUCENT,
        ).apply {
            this.gravity = gravity
            y = dp(8)
            x = if (NexusCopilotState.overlayPosition == "left" ||
                NexusCopilotState.overlayPosition == "right"
            ) {
                dp(4)
            } else {
                0
            }
        }
    }

    private fun clearRefs() {
        barView = null
        rootView = null
        innerView = null
        titleView = null
        metricsRow = null
        footerLogo = null
        footerTime = null
        footerDistance = null
        footerSep = null
    }

    private fun dp(v: Int): Int =
        TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            v.toFloat(),
            context.resources.displayMetrics,
        ).toInt()

    private fun sp(v: Int): Int =
        TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_SP,
            v.toFloat(),
            context.resources.displayMetrics,
        ).toInt()
}
