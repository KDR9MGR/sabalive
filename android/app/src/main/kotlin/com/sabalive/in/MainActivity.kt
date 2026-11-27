package com.sabalive.`in`

import android.app.ActivityManager
import android.media.MediaDrm
import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import com.sabalive.`in`.beauty.BeautyChannel
import com.sabalive.`in`.music.MusicChannel
import java.security.MessageDigest
import java.util.UUID

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // The beauty filter for lives on MS cloud (video lives); see lib/services/beauty_filter.dart. Nothing runs until the host switches Beauty on.
        BeautyChannel(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
        // Playing a song from the phone into a live on MS cloud; see lib/services/livekit_music_engine.dart. Nothing runs until the host starts a song.
        MusicChannel(flutterEngine.dartExecutor.binaryMessenger)
        // What kind of phone this is (RAM, chip), for light mode on budget phones; see lib/core/media/device_performance.dart. Read-only.
        DeviceFactsChannel(flutterEngine.dartExecutor.binaryMessenger, applicationContext)

        // Screenshot / screen-recording protection: FLAG_SECURE makes the system show a black picture instead of this
        // window to screenshots, screen recorders, casting and the recent-apps thumbnail. The Dart side decides when
        // (a switch in the admin panel); see lib/services/screen_protection.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.sabalive.in/screen_protection")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setSecure" -> {
                        val on = call.argument<Boolean>("on") ?: false
                        runOnUiThread {
                            if (on) {
                                window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            } else {
                                window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            }
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        // A hardware-backed device id for bans: the Widevine DRM device id outlives a factory reset (the Android id does
        // not). Only a SHA-256 of it leaves the phone; null when the phone has no Widevine DRM. See
        // lib/services/device_identity_service.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.sabalive.in/device_ids")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "drmId" -> result.success(drmDeviceId())
                    else -> result.notImplemented()
                }
            }

        // How this app's earlier processes ended (crash, native crash, freeze, killed for memory...), as Android recorded it.
        // Reported to the crash dashboard on the next start; see lib/services/crash_reporting.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.sabalive.in/exit_info")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "recent" -> result.success(recentExits())
                    else -> result.notImplemented()
                }
            }
    }

    // ApplicationExitInfo exists from Android 11 (API 30); an older phone, or any failure, answers with an empty list.
    private fun recentExits(): List<Map<String, Any?>> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return emptyList()
        return try {
            val manager = getSystemService(ACTIVITY_SERVICE) as ActivityManager
            manager.getHistoricalProcessExitReasons(packageName, 0, 10).map {
                mapOf(
                    "reason" to it.reason,
                    "status" to it.status,
                    "importance" to it.importance,
                    "timestamp" to it.timestamp,
                    "rssKb" to it.rss,
                    "description" to it.description,
                )
            }
        } catch (e: Exception) {
            emptyList()
        }
    }

    private fun drmDeviceId(): String? {
        return try {
            val widevine = UUID(-0x121074568629b532L, -0x5c37d8232ae2de13L)
            val drm = MediaDrm(widevine)
            try {
                val raw = drm.getPropertyByteArray(MediaDrm.PROPERTY_DEVICE_UNIQUE_ID)
                MessageDigest.getInstance("SHA-256").digest(raw).joinToString("") { "%02x".format(it) }
            } finally {
                drm.release()
            }
        } catch (e: Exception) {
            null
        }
    }
}
