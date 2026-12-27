package com.dylontech.gamepadroid

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val preferences = getSharedPreferences("controller_layout", MODE_PRIVATE)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gamepadroid/settings")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "load" -> result.success(mapOf(
                        "introComplete" to preferences.getBoolean("introComplete", false),
                        "originalView" to preferences.getBoolean("originalView", false),
                        "lastAddress" to preferences.getString("lastAddress", null)
                    ))
                    "lastAddress" -> {
                        val address = call.arguments as? String
                        if (address == null) {
                            result.error("INVALID", "Missing address", null)
                        } else if (preferences.edit().putString("lastAddress", address).commit()) {
                            result.success(null)
                        } else {
                            result.error("SAVE_FAILED", "Could not save address", null)
                        }
                    }
                    "introComplete", "originalView" -> {
                        val value = call.arguments as? Boolean
                        if (value == null) {
                            result.error("INVALID", "Missing view preference", null)
                        } else if (preferences.edit().putBoolean(call.method, value).commit()) {
                            result.success(null)
                        } else {
                            result.error("SAVE_FAILED", "Could not save settings", null)
                        }
                    }
                    "openWebsite" -> {
                        try {
                            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://www.dylontech.com/")))
                            result.success(null)
                        } catch (_: ActivityNotFoundException) {
                            result.error("NO_BROWSER", "No browser available", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gamepadroid/appearance")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "load" -> result.success(preferences.getString("appearance_v1", null))
                    "save" -> {
                        val style = call.arguments as? String
                        if (style !in listOf("arcade", "xbox", "minimal", "apple", "play")) {
                            result.error("INVALID", "Unknown appearance", null)
                        } else if (preferences.edit().putString("appearance_v1", style).commit()) {
                            result.success(null)
                        } else {
                            result.error("SAVE_FAILED", "Could not save appearance", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gamepadroid/profiles")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "load" -> result.success(preferences.getString("profiles_v1", null))
                    "save" -> {
                        val profiles = call.arguments as? String
                        if (profiles == null) {
                            result.error("INVALID", "Missing profiles", null)
                        } else if (preferences.edit().putString("profiles_v1", profiles).commit()) {
                            result.success(null)
                        } else {
                            result.error("SAVE_FAILED", "Could not save profiles", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
