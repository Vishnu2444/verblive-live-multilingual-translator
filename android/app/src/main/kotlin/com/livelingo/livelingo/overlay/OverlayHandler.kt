package com.livelingo.livelingo.overlay

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.net.Uri
import android.provider.Settings
import android.text.TextUtils
import android.util.Log
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.TextView
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Handles the floating subtitle overlay window.
 * Features:
 * - On-screen Close button (✕) to dismiss and stop session
 * - On-screen Size manipulation (A-, A+, ↔ width toggle)
 * - On-screen Edit option (✎) with mode switcher (Both, Trans, Orig) and Studio launcher
 * - Multi-directional drag gesture
 */
class OverlayHandler(
    private val activity: Activity,
    private val channel: MethodChannel
) : MethodChannel.MethodCallHandler {

    companion object {
        private const val TAG = "OverlayHandler"
    }

    private var windowManager: WindowManager? = null
    private var overlayView: View? = null
    private var overlayContainerView: LinearLayout? = null
    private var overlayParams: WindowManager.LayoutParams? = null
    private var originalTextView: TextView? = null
    private var translatedTextView: TextView? = null
    private var editModeButton: TextView? = null
    private var themeToggleButton: TextView? = null
    private var syncTimeBadge: TextView? = null
    private var actionButtons: MutableList<TextView> = mutableListOf()
    private var isOverlayVisible = false
    private var overlayIsDarkMode = true
    private var lastAppliedSequence: Long = -1L
    private var pendingResult: MethodChannel.Result? = null

    // Current style & state
    private var fontSize = 18f
    private var textColor = Color.WHITE
    private var bgColor = Color.BLACK
    private var bgOpacity = 0.7f
    private var hasOutline = true
    private var outlineWidth = 1.5f
    private var windowWidthPercent = 0.9f
    private var bottomOffset = 100f
    private var currentMode = "both"
    private var textAlign = "center"

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "showOverlay" -> showOverlay(call, result)
            "hideOverlay" -> hideOverlay(result)
            "updateText" -> updateText(call, result)
            "updateStyle" -> updateStyle(call, result)
            "setThemeMode" -> setOverlayThemeMode(call, result)
            "hasOverlayPermission" -> {
                result.success(Settings.canDrawOverlays(activity))
            }
            "requestOverlayPermission" -> requestOverlayPermission(result)
            else -> result.notImplemented()
        }
    }

    private fun requestOverlayPermission(result: MethodChannel.Result) {
        if (Settings.canDrawOverlays(activity)) {
            result.success(true)
            return
        }

        pendingResult = result
        val intent = Intent(
            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
            Uri.parse("package:${activity.packageName}")
        )
        activity.startActivityForResult(
            intent,
            com.livelingo.livelingo.MainActivity.OVERLAY_PERMISSION_REQUEST_CODE
        )
    }

    fun onOverlayPermissionResult(granted: Boolean) {
        pendingResult?.success(granted)
        pendingResult = null
    }

    fun checkAndResolvePendingPermission() {
        pendingResult?.let { result ->
            val granted = Settings.canDrawOverlays(activity)
            result.success(granted)
            pendingResult = null
        }
    }

    private fun showOverlay(call: MethodCall, result: MethodChannel.Result) {
        if (!Settings.canDrawOverlays(activity)) {
            result.error("NO_PERMISSION", "Overlay permission not granted", null)
            return
        }

        // Parse style parameters
        fontSize = (call.argument<Double>("fontSize") ?: 18.0).toFloat()
        textColor = call.argument<Long>("textColor")?.toInt() ?: Color.WHITE
        bgColor = call.argument<Long>("backgroundColor")?.toInt() ?: Color.BLACK
        bgOpacity = (call.argument<Double>("backgroundOpacity") ?: 0.7).toFloat()
        hasOutline = call.argument<Boolean>("hasOutline") ?: true
        outlineWidth = (call.argument<Double>("outlineWidth") ?: 1.5).toFloat()
        windowWidthPercent = (call.argument<Double>("windowWidth") ?: 0.9).toFloat()
        bottomOffset = (call.argument<Double>("bottomOffset") ?: 100.0).toFloat()
        textAlign = call.argument<String>("textAlign") ?: "center"
        overlayIsDarkMode = call.argument<Boolean>("isDarkMode") ?: true
        lastAppliedSequence = -1L
        val initialOriginal = call.argument<String>("initialOriginalText") ?: "VerbLive Live Captions"
        val initialTranslated = call.argument<String>("initialTranslatedText") ?: "Listening for audio..."
        val initialMode = call.argument<String>("displayMode") ?: "both"

        activity.runOnUiThread {
            try {
                if (isOverlayVisible) {
                    removeOverlay()
                }
                createOverlay(initialOriginal, initialTranslated, initialMode)
                result.success(true)
            } catch (e: Exception) {
                Log.e(TAG, "Failed to show overlay", e)
                result.error("OVERLAY_FAILED", e.message, null)
            }
        }
    }

    private fun createOverlay(
        initialOriginal: String = "VerbLive Live Captions",
        initialTranslated: String = "Listening for audio...",
        mode: String = "both"
    ) {
        currentMode = mode
        val wm = activity.getSystemService(Context.WINDOW_SERVICE) as? WindowManager
            ?: throw IllegalStateException("WindowManager not available")
        windowManager = wm

        val displayMetrics = activity.resources.displayMetrics
        val screenWidth = displayMetrics.widthPixels
        val overlayWidth = (screenWidth * windowWidthPercent).toInt()

        // Create main container layout
        actionButtons.clear()
        val container = LinearLayout(activity).apply {
            orientation = LinearLayout.VERTICAL
            minimumHeight = dpToPx(72)
            setPadding(dpToPx(12), dpToPx(8), dpToPx(12), dpToPx(10))
        }
        overlayContainerView = container

        // ── 1. Top Header Bar: Drag Handle + Sync Time + Theme Toggle + Size, Edit, Close ──
        val headerBar = LinearLayout(activity).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, 0, 0, dpToPx(6))
        }

        // Minimalist Drag Grip Capsule (clean, non-branded)
        val dragHandle = View(activity).apply {
            layoutParams = LinearLayout.LayoutParams(dpToPx(22), dpToPx(4)).apply {
                gravity = Gravity.CENTER_VERTICAL
                marginStart = dpToPx(2)
            }
            background = android.graphics.drawable.GradientDrawable().apply {
                setColor(Color.argb(95, 251, 114, 94))
                cornerRadius = dpToPx(2).toFloat()
            }
        }
        headerBar.addView(dragHandle)

        val timeBadge = TextView(activity).apply {
            text = "00:00"
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 9.5f)
            setTypeface(Typeface.create("sans-serif-medium", Typeface.BOLD))
            includeFontPadding = false
            setPadding(dpToPx(6), dpToPx(3), dpToPx(6), dpToPx(3))
            visibility = View.VISIBLE
        }
        syncTimeBadge = timeBadge
        headerBar.addView(timeBadge, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT,
            LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply {
            marginStart = dpToPx(6)
            gravity = Gravity.CENTER_VERTICAL
        })

        // Spacer between drag handle and action buttons
        val spacer = View(activity).apply {
            layoutParams = LinearLayout.LayoutParams(0, 1, 1.0f)
        }
        headerBar.addView(spacer)

        // Action Buttons Group Container
        val actionsLayout = LinearLayout(activity).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }

        // 0. Dark/Light Theme Toggle on top header
        val btnTheme = createIconButton(if (overlayIsDarkMode) "☀" else "🌙", Color.argb(55, 251, 114, 94)) {
            overlayIsDarkMode = !overlayIsDarkMode
            applyOverlayThemeColors()
            channel.invokeMethod("onThemeModeChanged", overlayIsDarkMode)
        }
        themeToggleButton = btnTheme
        actionButtons.add(btnTheme)
        actionsLayout.addView(btnTheme)
        addMarginEnd(btnTheme, dpToPx(4))

        // 1. Size Manipulation: A- (Decrease Font Size)
        val btnFontSmaller = createIconButton("A-", Color.argb(45, 255, 255, 255)) {
            fontSize = (fontSize - 2f).coerceAtLeast(11f)
            applyFontSize()
        }
        actionButtons.add(btnFontSmaller)
        actionsLayout.addView(btnFontSmaller)
        addMarginEnd(btnFontSmaller, dpToPx(4))

        // 2. Size Manipulation: A+ (Increase Font Size)
        val btnFontBigger = createIconButton("A+", Color.argb(45, 255, 255, 255)) {
            fontSize = (fontSize + 2f).coerceAtMost(32f)
            applyFontSize()
        }
        actionButtons.add(btnFontBigger)
        actionsLayout.addView(btnFontBigger)
        addMarginEnd(btnFontBigger, dpToPx(4))

        // 3. Size Manipulation: ↔ (Cycle Box Width)
        val btnWidthToggle = createIconButton("↔", Color.argb(45, 255, 255, 255)) {
            windowWidthPercent = when {
                windowWidthPercent < 0.8f -> 0.92f
                windowWidthPercent < 0.95f -> 0.98f
                else -> 0.76f
            }
            overlayParams?.let { params ->
                val metrics = activity.resources.displayMetrics
                params.width = (metrics.widthPixels * windowWidthPercent).toInt()
                try {
                    windowManager?.updateViewLayout(overlayView, params)
                } catch (e: Exception) {
                    Log.w(TAG, "Error updating window width", e)
                }
            }
        }
        actionButtons.add(btnWidthToggle)
        actionsLayout.addView(btnWidthToggle)
        addMarginEnd(btnWidthToggle, dpToPx(4))

        // 4. Edit Option: ✎ (Clean 1-tap mode cycle: Both -> Trans -> Orig)
        val updateEditLabel = {
            val modeLabel = when (currentMode) {
                "translation" -> "Trans"
                "original" -> "Orig"
                else -> "Both"
            }
            editModeButton?.text = "✎ $modeLabel"
        }
        val btnEdit = createIconButton("✎ Both", Color.argb(60, 206, 189, 255)) {
            currentMode = when (currentMode) {
                "both" -> "translation"
                "translation" -> "original"
                else -> "both"
            }
            updateModeVisibility()
            updateEditLabel()
            channel.invokeMethod("onModeChanged", currentMode)
        }
        editModeButton = btnEdit
        actionButtons.add(btnEdit)
        updateEditLabel()
        actionsLayout.addView(btnEdit)
        addMarginEnd(btnEdit, dpToPx(4))

        // 5. Close Button: ✕ (Close Overlay & Stop Session)
        val btnClose = createIconButton("✕", Color.argb(160, 235, 75, 75)) {
            removeOverlay()
            channel.invokeMethod("onCloseRequested", null)
        }
        val lpClose = LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT,
            LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply {
            gravity = Gravity.CENTER_VERTICAL
        }
        btnClose.layoutParams = lpClose
        actionsLayout.addView(btnClose)

        headerBar.addView(actionsLayout)
        container.addView(headerBar)

        // ── 2. Subtitle Content Area ──

        // Original text view (for "both" or "original" mode)
        originalTextView = createSubtitleTextView().apply {
            val alphaText = Color.argb(195, Color.red(textColor), Color.green(textColor), Color.blue(textColor))
            setTextColor(alphaText)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, fontSize * 0.85f)
            setTypeface(Typeface.create("sans-serif", Typeface.NORMAL))
            text = initialOriginal
            visibility = if (mode == "translation") View.GONE else View.VISIBLE
        }
        val origLp = LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply {
            bottomMargin = dpToPx(4)
        }
        container.addView(originalTextView, origLp)

        // Translated text view
        translatedTextView = createSubtitleTextView().apply {
            setTextColor(textColor)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, fontSize)
            setTypeface(Typeface.create("sans-serif-medium", Typeface.BOLD))
            text = initialTranslated
            visibility = if (mode == "original") View.GONE else View.VISIBLE
        }
        val transLp = LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT
        )
        container.addView(translatedTextView, transLp)

        // Layout params for overlay window - floats above all mobile apps including full-screen video
        val yOffset = dpToPx(bottomOffset.toInt().coerceIn(60, 400))
        val params = WindowManager.LayoutParams(
            overlayWidth,
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL
            x = 0
            y = yOffset
        }

        // Store reference for subsequent layout updates
        overlayParams = params

        // Make draggable
        setupDragListener(container, params)

        try {
            windowManager?.addView(container, params)
            overlayView = container
            isOverlayVisible = true
            applyOverlayThemeColors()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to add view to WindowManager", e)
            throw e
        }
    }

    private fun setOverlayThemeMode(call: MethodCall, result: MethodChannel.Result) {
        val isDark = call.argument<Boolean>("isDarkMode") ?: true
        overlayIsDarkMode = isDark
        activity.runOnUiThread {
            if (isOverlayVisible) {
                applyOverlayThemeColors()
            }
            result.success(true)
        }
    }

    private fun applyOverlayThemeColors() {
        val bgAlpha = ((bgOpacity.coerceIn(0.5f, 1.0f)) * 255).toInt().coerceIn(135, 255)
        val effectiveBg = if (overlayIsDarkMode) {
            if (bgColor == Color.WHITE || Color.luminance(bgColor) > 0.7f) Color.rgb(26, 29, 37) else bgColor
        } else {
            Color.rgb(255, 255, 255)
        }
        val r = Color.red(effectiveBg)
        val g = Color.green(effectiveBg)
        val b = Color.blue(effectiveBg)

        overlayContainerView?.background = android.graphics.drawable.GradientDrawable().apply {
            setColor(Color.argb(bgAlpha, r, g, b))
            cornerRadius = dpToPx(14).toFloat()
            val strokeCol = if (overlayIsDarkMode) {
                Color.argb(75, 255, 255, 255)
            } else {
                Color.argb(120, 251, 114, 94)
            }
            setStroke(dpToPx(1), strokeCol)
        }

        val effectivePrimaryText = if (overlayIsDarkMode) {
            if (Color.luminance(textColor) < 0.25f) Color.WHITE else textColor
        } else {
            Color.rgb(23, 26, 36)
        }
        val origAlphaColor = Color.argb(
            200,
            Color.red(effectivePrimaryText),
            Color.green(effectivePrimaryText),
            Color.blue(effectivePrimaryText)
        )
        originalTextView?.setTextColor(origAlphaColor)
        translatedTextView?.setTextColor(effectivePrimaryText)
        if (hasOutline && overlayIsDarkMode) {
            originalTextView?.setShadowLayer(outlineWidth * 2f, 0f, 0f, Color.BLACK)
            translatedTextView?.setShadowLayer(outlineWidth * 2f, 0f, 0f, Color.BLACK)
        } else {
            originalTextView?.setShadowLayer(0f, 0f, 0f, Color.TRANSPARENT)
            translatedTextView?.setShadowLayer(0f, 0f, 0f, Color.TRANSPARENT)
        }

        val badgeBg = if (overlayIsDarkMode) Color.argb(48, 255, 255, 255) else Color.argb(255, 224, 229, 239)
        val badgeFg = if (overlayIsDarkMode) Color.WHITE else Color.rgb(23, 26, 36)
        syncTimeBadge?.apply {
            setTextColor(badgeFg)
            background = android.graphics.drawable.GradientDrawable().apply {
                setColor(badgeBg)
                cornerRadius = dpToPx(999).toFloat()
            }
        }
        themeToggleButton?.text = if (overlayIsDarkMode) "☀" else "🌙"
        for (btn in actionButtons) {
            btn.setTextColor(if (overlayIsDarkMode) Color.WHITE else Color.rgb(23, 26, 36))
            val btnTint = if (btn == themeToggleButton) {
                if (overlayIsDarkMode) Color.argb(75, 251, 114, 94) else Color.argb(220, 255, 239, 230)
            } else if (btn == editModeButton) {
                if (overlayIsDarkMode) Color.argb(65, 206, 189, 255) else Color.argb(230, 232, 221, 255)
            } else {
                if (overlayIsDarkMode) Color.argb(45, 255, 255, 255) else Color.argb(255, 224, 229, 239)
            }
            btn.background = android.graphics.drawable.GradientDrawable().apply {
                setColor(btnTint)
                cornerRadius = dpToPx(999).toFloat()
            }
        }
    }

    private fun applyFontSize() {
        originalTextView?.setTextSize(TypedValue.COMPLEX_UNIT_SP, fontSize * 0.85f)
        translatedTextView?.setTextSize(TypedValue.COMPLEX_UNIT_SP, fontSize)
        originalTextView?.requestLayout()
        translatedTextView?.requestLayout()
        overlayView?.requestLayout()
    }

    private fun updateModeVisibility() {
        when (currentMode) {
            "original" -> {
                originalTextView?.visibility = View.VISIBLE
                translatedTextView?.visibility = View.GONE
            }
            "translation" -> {
                originalTextView?.visibility = View.GONE
                translatedTextView?.visibility = View.VISIBLE
            }
            "both" -> {
                originalTextView?.visibility = View.VISIBLE
                translatedTextView?.visibility = View.VISIBLE
            }
        }
        originalTextView?.requestLayout()
        translatedTextView?.requestLayout()
        overlayView?.requestLayout()
    }

    private fun createIconButton(label: String, bgTint: Int, onClick: () -> Unit): TextView {
        return TextView(activity).apply {
            text = label
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 10.5f)
            setTextColor(Color.WHITE)
            setTypeface(Typeface.create("sans-serif-medium", Typeface.BOLD))
            includeFontPadding = false
            letterSpacing = 0.02f
            gravity = Gravity.CENTER
            setPadding(dpToPx(8), dpToPx(4), dpToPx(8), dpToPx(4))

            background = android.graphics.drawable.GradientDrawable().apply {
                setColor(bgTint)
                cornerRadius = dpToPx(999).toFloat()
            }

            isClickable = true
            isFocusable = false

            setOnClickListener {
                onClick()
            }
        }
    }

    private fun addMarginEnd(view: View, marginPx: Int) {
        val lp = LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT,
            LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply {
            marginEnd = marginPx
            gravity = Gravity.CENTER_VERTICAL
        }
        view.layoutParams = lp
    }

    private fun createSubtitleTextView(): TextView {
        val (gravityAlign, textAlignmentVal) = when (textAlign.lowercase()) {
            "left", "start" -> Pair(Gravity.START or Gravity.CENTER_VERTICAL, View.TEXT_ALIGNMENT_TEXT_START)
            "right", "end" -> Pair(Gravity.END or Gravity.CENTER_VERTICAL, View.TEXT_ALIGNMENT_TEXT_END)
            else -> Pair(Gravity.CENTER_HORIZONTAL or Gravity.CENTER_VERTICAL, View.TEXT_ALIGNMENT_CENTER)
        }

        return TextView(activity).apply {
            gravity = gravityAlign
            textAlignment = textAlignmentVal
            includeFontPadding = false
            setTypeface(Typeface.create("sans-serif", Typeface.NORMAL))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, fontSize)
            setTextColor(textColor)
            setLineSpacing(dpToPx(3).toFloat(), 1.15f)
            letterSpacing = 0.01f
            isSingleLine = false
            maxLines = 4
            ellipsize = TextUtils.TruncateAt.END
            if (hasOutline) {
                setShadowLayer(outlineWidth * 2f, 0f, 0f, Color.BLACK)
            }
            setPadding(dpToPx(6), dpToPx(3), dpToPx(6), dpToPx(3))
            text = ""
        }
    }

    private fun setupDragListener(view: View, params: WindowManager.LayoutParams) {
        var initialX = 0
        var initialY = 0
        var initialTouchX = 0f
        var initialTouchY = 0f
        var isDragging = false

        view.setOnTouchListener { _, event ->
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    initialX = params.x
                    initialY = params.y
                    initialTouchX = event.rawX
                    initialTouchY = event.rawY
                    isDragging = false
                    false // Return false so child buttons can receive click events!
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = event.rawX - initialTouchX
                    val dy = event.rawY - initialTouchY
                    if (Math.hypot(dx.toDouble(), dy.toDouble()) > dpToPx(8) || isDragging) {
                        isDragging = true
                        params.x = initialX + dx.toInt()
                        params.y = (initialY - dy.toInt()).coerceIn(dpToPx(20), dpToPx(600))
                        overlayParams?.x = params.x
                        overlayParams?.y = params.y
                        try {
                            windowManager?.updateViewLayout(view, params)
                        } catch (e: Exception) {
                            Log.w(TAG, "Error updating dragged overlay layout", e)
                        }
                        true
                    } else {
                        false
                    }
                }
                MotionEvent.ACTION_UP -> {
                    isDragging
                }
                else -> false
            }
        }
    }

    private fun hideOverlay(result: MethodChannel.Result) {
        activity.runOnUiThread {
            removeOverlay()
            result.success(true)
        }
    }

    private fun removeOverlay() {
        try {
            overlayView?.let { view ->
                if (view.isAttachedToWindow) {
                    windowManager?.removeView(view)
                } else {
                    windowManager?.removeViewImmediate(view)
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "Error removing overlay", e)
        }
        overlayView = null
        overlayContainerView = null
        overlayParams = null
        originalTextView = null
        translatedTextView = null
        editModeButton = null
        themeToggleButton = null
        syncTimeBadge = null
        actionButtons.clear()
        isOverlayVisible = false
    }

    private fun formatSyncBadge(startMs: Long?, endMs: Long?): String {
        if (startMs == null || startMs < 0L) return ""
        val sSec = (startMs / 1000L).toInt()
        val sMin = sSec / 60
        val sRem = sSec % 60
        if (endMs != null && endMs > startMs) {
            val eSec = (endMs / 1000L).toInt()
            val eMin = eSec / 60
            val eRem = eSec % 60
            return String.format("%02d:%02d-%02d:%02d", sMin, sRem, eMin, eRem)
        }
        return String.format("%02d:%02d", sMin, sRem)
    }

    private fun updateText(call: MethodCall, result: MethodChannel.Result) {
        val originalText = call.argument<String>("originalText") ?: ""
        val translatedText = call.argument<String>("translatedText") ?: ""
        val displayMode = call.argument<String>("displayMode") ?: currentMode
        val sequence = call.argument<Number>("sequence")?.toLong()
        val startMs = call.argument<Number>("startMs")?.toLong()
        val endMs = call.argument<Number>("endMs")?.toLong()

        if (sequence != null && sequence < lastAppliedSequence) {
            result.success(false)
            return
        }
        if (sequence != null) {
            lastAppliedSequence = sequence
        }
        currentMode = displayMode

        activity.runOnUiThread {
            val modeLabel = when (currentMode) {
                "translation" -> "Trans"
                "original" -> "Orig"
                else -> "Both"
            }
            editModeButton?.text = "✎ $modeLabel"
            val tsText = formatSyncBadge(startMs, endMs)
            if (tsText.isNotEmpty()) {
                syncTimeBadge?.text = tsText
            }
            when (currentMode) {
                "original" -> {
                    originalTextView?.visibility = View.VISIBLE
                    originalTextView?.text = originalText
                    translatedTextView?.visibility = View.GONE
                }
                "translation" -> {
                    originalTextView?.visibility = View.GONE
                    translatedTextView?.visibility = View.VISIBLE
                    translatedTextView?.text = translatedText
                }
                "both" -> {
                    if (originalText.isNotEmpty()) {
                        originalTextView?.visibility = View.VISIBLE
                        originalTextView?.text = originalText
                    } else {
                        originalTextView?.visibility = View.GONE
                    }
                    translatedTextView?.visibility = View.VISIBLE
                    translatedTextView?.text = translatedText.ifEmpty { originalText }
                }
            }

            originalTextView?.requestLayout()
            translatedTextView?.requestLayout()
            overlayView?.requestLayout()
            overlayView?.invalidate()

            overlayParams?.let { params ->
                try {
                    windowManager?.updateViewLayout(overlayView, params)
                } catch (e: Exception) {
                    Log.w(TAG, "Error in updateViewLayout during updateText", e)
                }
            }
        }

        result.success(true)
    }

    private fun updateStyle(call: MethodCall, result: MethodChannel.Result) {
        fontSize = (call.argument<Double>("fontSize") ?: fontSize.toDouble()).toFloat()
        textColor = call.argument<Long>("textColor")?.toInt() ?: textColor
        bgColor = call.argument<Long>("backgroundColor")?.toInt() ?: bgColor
        bgOpacity = (call.argument<Double>("backgroundOpacity") ?: bgOpacity.toDouble()).toFloat()
        hasOutline = call.argument<Boolean>("hasOutline") ?: hasOutline
        outlineWidth = (call.argument<Double>("outlineWidth") ?: outlineWidth.toDouble()).toFloat()
        windowWidthPercent = (call.argument<Double>("windowWidth") ?: windowWidthPercent.toDouble()).toFloat()
        textAlign = call.argument<String>("textAlign") ?: textAlign

        activity.runOnUiThread {
            if (isOverlayVisible) {
                val originalText = originalTextView?.text?.toString() ?: ""
                val translatedText = translatedTextView?.text?.toString() ?: ""

                removeOverlay()
                createOverlay(originalText, translatedText, currentMode)
            }
            result.success(true)
        }
    }

    fun cleanup() {
        removeOverlay()
    }

    private fun dpToPx(dp: Int): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            dp.toFloat(),
            activity.resources.displayMetrics
        ).toInt()
    }
}
