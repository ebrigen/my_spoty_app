package com.example.my_spoty_app

import android.content.Intent
import android.support.v4.media.MediaMetadataCompat
import android.support.v4.media.session.PlaybackStateCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Let PlaybackService call back into Dart for media button presses.
        PlaybackService.flutterEngine = flutterEngine
        val methodChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "my_spoty_app/background_audio"
        )
        methodChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    startService(Intent(this, PlaybackService::class.java))
                    result.success(null)
                }
                "stop" -> {
                    stopService(Intent(this, PlaybackService::class.java))
                    result.success(null)
                }
                "updateMetadata" -> {
                    val metadata = buildMetadata(call.arguments as? Map<*, *>)
                    val service = PlaybackService.instance
                    if (service != null && metadata != null) {
                        service.updateMetadata(metadata)
                    } else if (metadata != null) {
                        // Service not created yet: stash for onCreate.
                        PlaybackService.pendingMetadata = metadata
                    }
                    result.success(null)
                }
                "updatePlaybackState" -> {
                    val state = buildPlaybackState(call.arguments as? Map<*, *>)
                    val service = PlaybackService.instance
                    if (service != null && state != null) {
                        service.updatePlaybackState(state)
                    } else if (state != null) {
                        PlaybackService.pendingPlaybackState = state
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        channel = methodChannel
    }

    override fun onDestroy() {
        channel?.setMethodCallHandler(null)
        channel = null
        PlaybackService.flutterEngine = null
        super.onDestroy()
    }

    private fun buildMetadata(args: Map<*, *>?): MediaMetadataCompat? {
        if (args == null) return null
        val title = args["title"] as? String ?: return null
        val builder = MediaMetadataCompat.Builder()
            .putString(MediaMetadataCompat.METADATA_KEY_TITLE, title)
        (args["artist"] as? String)?.let {
            builder.putString(MediaMetadataCompat.METADATA_KEY_ARTIST, it)
        }
        (args["durationMs"] as? Number)?.let {
            builder.putLong(MediaMetadataCompat.METADATA_KEY_DURATION, it.toLong())
        }
        (args["id"] as? String)?.let {
            builder.putString(MediaMetadataCompat.METADATA_KEY_MEDIA_ID, it)
        }
        return builder.build()
    }

    private fun buildPlaybackState(args: Map<*, *>?): PlaybackStateCompat? {
        if (args == null) return null
        val playing = args["playing"] as? Boolean ?: return null
        val state = if (playing) {
            PlaybackStateCompat.STATE_PLAYING
        } else {
            PlaybackStateCompat.STATE_PAUSED
        }
        val position = (args["positionMs"] as? Number)?.toLong() ?: 0L
        return PlaybackStateCompat.Builder()
            .setActions(
                PlaybackStateCompat.ACTION_PLAY or
                    PlaybackStateCompat.ACTION_PAUSE or
                    PlaybackStateCompat.ACTION_PLAY_PAUSE or
                    PlaybackStateCompat.ACTION_SKIP_TO_NEXT or
                    PlaybackStateCompat.ACTION_SKIP_TO_PREVIOUS
            )
            .setState(state, position.coerceAtLeast(0L), 1f)
            .build()
    }
}