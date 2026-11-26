package com.sabalive.`in`.beauty

import android.util.Log
import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import com.cloudwebrtc.webrtc.video.LocalVideoTrack
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * The bridge between the app (lib/services/beauty_filter.dart) and [BeautyVideoProcessor]: "com.sabalive.in/beauty".
 *
 *   available()                        -> true when the video library's plugin is up (a live on MS cloud can be filtered)
 *   attach(trackId)                    -> puts the filter on that local camera track; true when it is there. A camera switch makes a NEW track, so the app attaches again.
 *   set(on, smooth, whiten, redness, sharpness) -> the levels (0..1); also kept for the next attach
 *   detach()                           -> takes the filter off and frees it
 *
 * Every answer is a plain value and nothing here throws into Flutter: a failure answers false.
 */
class BeautyChannel(messenger: BinaryMessenger) {
    private var track: LocalVideoTrack? = null
    private var processor: BeautyVideoProcessor? = null
    private var on = false
    private var smooth = 0.0
    private var whiten = 0.0
    private var redness = 0.0
    private var sharpness = 0.0

    init {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            try {
                handle(call, result)
            } catch (t: Throwable) {
                Log.w(TAG, "beauty call ${call.method} failed: $t")
                result.success(false)
            }
        }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "available" -> result.success(FlutterWebRTCPlugin.sharedSingleton != null)
            "attach" -> result.success(attach(call.argument<String>("trackId")))
            "set" -> {
                on = call.argument<Boolean>("on") ?: false
                smooth = call.argument<Double>("smooth") ?: 0.0
                whiten = call.argument<Double>("whiten") ?: 0.0
                redness = call.argument<Double>("redness") ?: 0.0
                sharpness = call.argument<Double>("sharpness") ?: 0.0
                processor?.setParams(on, smooth, whiten, redness, sharpness)
                result.success(processor?.isBroken != true)
            }
            "detach" -> {
                detach()
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun attach(trackId: String?): Boolean {
        if (trackId.isNullOrEmpty()) return false
        val plugin = FlutterWebRTCPlugin.sharedSingleton ?: return false
        val local = plugin.getLocalTrack(trackId) as? LocalVideoTrack ?: return false
        if (track === local && processor != null) return true
        detach()
        val created = BeautyVideoProcessor()
        created.setParams(on, smooth, whiten, redness, sharpness)
        local.addProcessor(created)
        track = local
        processor = created
        return true
    }

    private fun detach() {
        val old = processor
        if (old != null) {
            track?.removeProcessor(old)
            old.release()
        }
        track = null
        processor = null
    }

    companion object {
        const val CHANNEL = "com.sabalive.in/beauty"
        private const val TAG = "SabaBeauty"
    }
}
