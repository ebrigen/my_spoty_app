package com.example.my_spoty_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import android.support.v4.media.MediaMetadataCompat
import android.support.v4.media.session.MediaSessionCompat
import android.support.v4.media.session.PlaybackStateCompat
import androidx.media.app.NotificationCompat.MediaStyle
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Foreground service that keeps the app process alive (and audio playing)
 * while the screen is off or the app is backgrounded, and exposes
 * lock-screen / notification media controls through a MediaSession.
 *
 * The actual audio is played by audioplayers; this service holds the
 * foreground state, shows a MediaStyle notification with transport
 * controls (previous / play-pause / next), and forwards button presses
 * to Dart over the "my_spoty_app/media_actions" MethodChannel.
 */
class PlaybackService : Service() {

    private var mediaSession: MediaSessionCompat? = null
    private var actionChannel: MethodChannel? = null
    private var lastPlaybackState: PlaybackStateCompat? = null
    private var isForeground = false

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
        setupMediaSession()
        applyPendingUpdates()
        instance = this
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Media button taps arrive as service intents carrying an action.
        val action = intent?.getStringExtra(EXTRA_ACTION)
        if (action != null) {
            sendAction(action)
            return START_STICKY
        }
        val notification = buildNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
        isForeground = true
        return START_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        instance = null
        isForeground = false
        mediaSession?.isActive = false
        mediaSession?.release()
        mediaSession = null
        actionChannel = null
        super.onDestroy()
    }

    /** Called from MainActivity when Dart pushes new track metadata. */
    fun updateMetadata(metadata: MediaMetadataCompat) {
        mediaSession?.setMetadata(metadata)
        refreshNotification()
    }

    /** Called from MainActivity when Dart pushes a new playback state. */
    fun updatePlaybackState(state: PlaybackStateCompat) {
        lastPlaybackState = state
        mediaSession?.setPlaybackState(state)
        refreshNotification()
    }

    private fun setupMediaSession() {
        val session = MediaSessionCompat(this, "PlaybackService")
        session.setCallback(object : MediaSessionCompat.Callback() {
            override fun onPlay() = sendAction("play")
            override fun onPause() = sendAction("pause")
            override fun onSkipToNext() = sendAction("next")
            override fun onSkipToPrevious() = sendAction("previous")
        })
        session.isActive = true
        mediaSession = session
    }

    /**
     * Dart may push metadata/state before the service has been created
     * (startService is async); MainActivity stashes those updates here and
     * we apply them once.
     */
    private fun applyPendingUpdates() {
        pendingMetadata?.let {
            updateMetadata(it)
            pendingMetadata = null
        }
        pendingPlaybackState?.let {
            updatePlaybackState(it)
            pendingPlaybackState = null
        }
    }

    /** Forwards a media button press to the Dart side. */
    private fun sendAction(action: String) {
        val engine = flutterEngine ?: return
        val channel = actionChannel ?: MethodChannel(
            engine.dartExecutor.binaryMessenger, ACTION_CHANNEL
        ).also { actionChannel = it }
        channel.invokeMethod("mediaAction", action)
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Playback",
                NotificationManager.IMPORTANCE_LOW
            )
            channel.setDescription("Shows while music is playing")
            val manager = getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(channel)
        }
    }

    private fun buildNotification(): Notification {
        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setOngoing(true)

        mediaSession?.let { session ->
            builder.setStyle(
                MediaStyle()
                    .setMediaSession(session.sessionToken)
                    .setShowActionsInCompactView(0, 1, 2)
            )
        }

        val playing =
            lastPlaybackState?.state == PlaybackStateCompat.STATE_PLAYING
        builder.addAction(0, "Previous", actionPendingIntent("previous"))
        builder.addAction(
            if (playing) android.R.drawable.ic_media_pause
            else android.R.drawable.ic_media_play,
            if (playing) "Pause" else "Play",
            actionPendingIntent(if (playing) "pause" else "play")
        )
        builder.addAction(0, "Next", actionPendingIntent("next"))

        return builder.build()
    }

    private fun actionPendingIntent(action: String): PendingIntent {
        val intent = Intent(this, PlaybackService::class.java).apply {
            this.action = ACTION_MEDIA_CONTROL
            putExtra(EXTRA_ACTION, action)
        }
        return PendingIntent.getService(
            this,
            action.hashCode(),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    private fun refreshNotification() {
        if (!isForeground) return
        val manager = getSystemService(NotificationManager::class.java)
        manager.notify(NOTIFICATION_ID, buildNotification())
    }

    companion object {
        const val CHANNEL_ID = "playback_channel"
        const val NOTIFICATION_ID = 1001
        const val ACTION_CHANNEL = "my_spoty_app/media_actions"
        private const val ACTION_MEDIA_CONTROL =
            "com.example.my_spoty_app.MEDIA_CONTROL"
        private const val EXTRA_ACTION = "action"

        /** Set while the service is alive, so MainActivity can route updates. */
        @JvmStatic
        var instance: PlaybackService? = null

        /** Set by MainActivity so the service can call back into Dart. */
        @JvmStatic
        var flutterEngine: FlutterEngine? = null

        /** Updates that arrived before the service was created. */
        @JvmStatic
        var pendingMetadata: MediaMetadataCompat? = null

        @JvmStatic
        var pendingPlaybackState: PlaybackStateCompat? = null
    }
}