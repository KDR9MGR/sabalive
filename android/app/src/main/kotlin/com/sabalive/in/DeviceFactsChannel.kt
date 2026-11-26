package com.sabalive.`in`

import android.app.ActivityManager
import android.content.Context
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * What kind of phone this is, for the app's light mode for budget phones (lib/core/media/device_performance.dart): "com.sabalive.in/device_facts".
 *
 *   facts() -> { totalRamMb, memoryClassMb, isLowRam, sdk, hardware, manufacturer, model }
 *
 * Read-only and cheap (it reads system numbers; nothing is stored or sent anywhere). Any failure answers an error and the app treats the phone as a standard one.
 */
class DeviceFactsChannel(messenger: BinaryMessenger, private val context: Context) {
    init {
        MethodChannel(messenger, "com.sabalive.in/device_facts").setMethodCallHandler { call, result ->
            if (call.method != "facts") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            try {
                val am = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                val info = ActivityManager.MemoryInfo()
                am.getMemoryInfo(info)
                result.success(
                    mapOf(
                        "totalRamMb" to (info.totalMem / (1024 * 1024)).toInt(),
                        "memoryClassMb" to am.memoryClass,
                        "isLowRam" to am.isLowRamDevice,
                        "sdk" to Build.VERSION.SDK_INT,
                        "hardware" to (Build.HARDWARE ?: ""),
                        "manufacturer" to (Build.MANUFACTURER ?: ""),
                        "model" to (Build.MODEL ?: ""),
                    )
                )
            } catch (t: Throwable) {
                result.error("facts", t.message, null)
            }
        }
    }
}
