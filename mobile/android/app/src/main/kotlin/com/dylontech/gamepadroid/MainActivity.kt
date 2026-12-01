package com.dylontech.gamepadroid

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val preferences = getSharedPreferences("controller_layout", MODE_PRIVATE)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gamepadroid/layout")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "load" -> result.success(preferences.getString("layout_v1", null))
                    "save" -> {
                        val layout = call.arguments as? String
                        if (layout == null) {
                            result.error("INVALID", "Missing layout", null)
                        } else if (preferences.edit().putString("layout_v1", layout).commit()) {
                            result.success(null)
                        } else {
                            result.error("SAVE_FAILED", "Could not save layout", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
