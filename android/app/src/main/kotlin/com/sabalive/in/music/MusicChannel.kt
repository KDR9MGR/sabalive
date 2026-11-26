package com.sabalive.`in`.music

import android.os.Handler
import android.os.Looper
import android.util.Log
import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import com.cloudwebrtc.webrtc.audio.AudioProcessingController
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * The bridge between the app (lib/services/livekit_music_engine.dart) and [MusicMixer]: "com.sabalive.in/music".
 *
 *   available()                       -> true when the video library's audio pipeline is up
 *   start(path, onlyMe, volume)       -> starts a song (any song that was playing stops); false when the pipeline is not there
 *   pause() / resume() / stop()       -> true
 *   setVolume(volume)                 -> 0..100
 *   (to the app) state(state, reason) and diag(text)
 *
 * The mixer is attached to the microphone path only while a song is on, so a live that never plays music is exactly what it was. Nothing here throws into Flutter.
 */
class MusicChannel(messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, CHANNEL)
    private val main = Handler(Looper.getMainLooper())
    private var mixer: MusicMixer? = null
    private var attached: AudioProcessingController? = null

    init {
        channel.setMethodCallHandler { call, result ->
            try {
                handle(call, result)
            } catch (t: Throwable) {
                Log.w(TAG, "music call ${call.method} failed: $t")
                result.success(false)
            }
        }
    }

    private fun pipeline(): AudioProcessingController? = try {
        FlutterWebRTCPlugin.sharedSingleton?.audioProcessingController
    } catch (_: Throwable) {
        null
    }

    private fun mixer(): MusicMixer = mixer ?: MusicMixer(
        emit = { state, reason -> main.post { channel.invokeMethod("state", mapOf("state" to state, "reason" to reason)) } },
        diag = { text -> main.post { channel.invokeMethod("diag", mapOf("text" to text)) } },
    ).also { mixer = it }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "available" -> result.success(pipeline() != null)
            "start" -> {
                val path = call.argument<String>("path")
                val pipe = pipeline()
                if (path.isNullOrEmpty() || pipe == null) {
                    result.success(false)
                    return
                }
                val m = mixer()
                if (attached !== pipe) {
                    attached?.capturePostProcessing?.removeProcessor(m)
                    pipe.capturePostProcessing.addProcessor(m)
                    attached = pipe
                }
                m.start(path, call.argument<Boolean>("onlyMe") ?: false, call.argument<Int>("volume") ?: 60)
                result.success(true)
            }
            "pause" -> { mixer?.pause(); result.success(true) }
            "resume" -> { mixer?.resume(); result.success(true) }
            "stop" -> {
                val m = mixer
                if (m != null) {
                    m.stop()
                    attached?.capturePostProcessing?.removeProcessor(m)
                    attached = null
                }
                result.success(true)
            }
            "setVolume" -> { mixer?.setVolume(call.argument<Int>("volume") ?: 60); result.success(true) }
            else -> result.notImplemented()
        }
    }

    companion object {
        const val CHANNEL = "com.sabalive.in/music"
        private const val TAG = "SabaMusic"
    }
}
