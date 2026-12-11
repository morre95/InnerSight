package com.innersight.innersight_mobile

import android.view.WindowManager.LayoutParams
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var previousBrightness: Float? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "innersight/game_display")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "dim" -> dimGameDisplay()
                    "restore" -> restoreBrightness()
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                result.success(null)
            }
    }

    private fun dimGameDisplay() {
        if (previousBrightness != null) return
        val attributes = window.attributes
        previousBrightness = attributes.screenBrightness
        attributes.screenBrightness = LayoutParams.BRIGHTNESS_OVERRIDE_OFF
        window.attributes = attributes
    }

    private fun restoreBrightness() {
        val brightness = previousBrightness ?: return
        val attributes = window.attributes
        attributes.screenBrightness = brightness
        window.attributes = attributes
        previousBrightness = null
    }
}
