package xyz.irinsho.irinsho_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaMetadata
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Build
import android.os.IBinder

/** System controls for the Flutter/libmpv player. No stream URLs are passed here. */
class PlaybackService : Service() {
    companion object {
        fun cancelFocusResume() { instance?.resumeAfterFocus = false }
        private const val CHANNEL = "media_playback"
        private const val NOTIFICATION = 4816
        var emit: ((String, Long) -> Unit)? = null
        private var instance: PlaybackService? = null
        fun update(context: Context, data: Map<*, *>) {
            val active = instance
            if (active != null) { active.applyState(data); return }
            if (data["playing"] != true) return
            val intent = Intent(context, PlaybackService::class.java).apply {
                putExtra("title", data["title"] as? String ?: "LumiArk")
                putExtra("position", (data["position"] as? Number)?.toLong() ?: 0L)
                putExtra("duration", (data["duration"] as? Number)?.toLong() ?: 0L)
                putExtra("playing", true)
                putExtra("rate", (data["rate"] as? Number)?.toFloat() ?: 1f)
                putExtra("next", data["next"] == true)
                putExtra("previous", data["previous"] == true)
            }
            if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent) else context.startService(intent)
        }
        fun stop(context: Context) { context.stopService(Intent(context, PlaybackService::class.java)) }
    }
    private lateinit var session: MediaSession
    private lateinit var audio: AudioManager
    private var focusRequest: AudioFocusRequest? = null
    private var hasFocus = false
    private var resumeAfterFocus = false
    private val focusListener = AudioManager.OnAudioFocusChangeListener { change ->
        when (change) {
            AudioManager.AUDIOFOCUS_LOSS -> { resumeAfterFocus = false; emit?.invoke("pause", 0); hasFocus = false }
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT, AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> {
                resumeAfterFocus = true; emit?.invoke("pause", 0)
            }
            AudioManager.AUDIOFOCUS_GAIN -> if (resumeAfterFocus) { resumeAfterFocus = false; emit?.invoke("play", 0) }
        }
    }
    override fun onCreate() {
        super.onCreate()
        instance = this
        audio = getSystemService(AUDIO_SERVICE) as AudioManager
        session = MediaSession(this, "LumiArk").apply {
            setCallback(object : MediaSession.Callback() {
                override fun onPlay() { emit?.invoke("play", 0) }
                override fun onPause() { resumeAfterFocus = false; emit?.invoke("pause", 0) }
                override fun onStop() { resumeAfterFocus = false; emit?.invoke("pause", 0); stopSelf() }
                override fun onSeekTo(pos: Long) { emit?.invoke("seek", pos) }
                override fun onSkipToNext() { emit?.invoke("next", 0) }
                override fun onSkipToPrevious() { emit?.invoke("previous", 0) }
            })
            isActive = true
        }
        if (Build.VERSION.SDK_INT >= 26) {
            (getSystemService(NOTIFICATION_SERVICE) as NotificationManager).createNotificationChannel(
                NotificationChannel(CHANNEL, "媒体播放", NotificationManager.IMPORTANCE_LOW))
        }
    }
    private fun focus(): Boolean {
        if (hasFocus) return true
        val result = if (Build.VERSION.SDK_INT >= 26) {
            val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MOVIE).build())
                .setOnAudioFocusChangeListener(focusListener).build()
            focusRequest = request
            audio.requestAudioFocus(request)
        } else {
            @Suppress("DEPRECATION")
            audio.requestAudioFocus(focusListener, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN)
        }
        hasFocus = result == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
        return hasFocus
    }
    private fun applyState(data: Map<*, *>) {
        val playing = data["playing"] == true
        val position = (data["position"] as? Number)?.toLong() ?: 0L
        val duration = (data["duration"] as? Number)?.toLong() ?: 0L
        val rate = (data["rate"] as? Number)?.toFloat() ?: 1f
        val title = data["title"] as? String ?: "LumiArk"
        val next = data["next"] == true
        val previous = data["previous"] == true
        if (playing && !focus()) emit?.invoke("pause", 0)
        val actions = PlaybackState.ACTION_PLAY or PlaybackState.ACTION_PAUSE or PlaybackState.ACTION_PLAY_PAUSE or
            PlaybackState.ACTION_SEEK_TO or (if (next) PlaybackState.ACTION_SKIP_TO_NEXT else 0L) or
            (if (previous) PlaybackState.ACTION_SKIP_TO_PREVIOUS else 0L)
        session.setMetadata(MediaMetadata.Builder().putString(MediaMetadata.METADATA_KEY_TITLE, title)
            .putLong(MediaMetadata.METADATA_KEY_DURATION, duration).build())
        session.setPlaybackState(PlaybackState.Builder().setActions(actions).setState(
            if (playing) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED, position, if (playing) rate else 0f).build())
        val launch = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        fun action(name: String, icon: Int): Notification.Action {
            val intent = PendingIntent.getService(this, name.hashCode(), Intent(this, PlaybackService::class.java).setAction(name),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            @Suppress("DEPRECATION")
            return Notification.Action.Builder(icon, name, intent).build()
        }
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL) else Notification.Builder(this)
        builder.setSmallIcon(applicationInfo.icon).setContentTitle(title).setContentIntent(launch).setOnlyAlertOnce(true)
            .setVisibility(Notification.VISIBILITY_PUBLIC).setOngoing(playing)
        var count = 0
        if (previous) { builder.addAction(action("previous", android.R.drawable.ic_media_previous)); count++ }
        builder.addAction(action(if (playing) "pause" else "play",
            if (playing) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play)); count++
        if (next) { builder.addAction(action("next", android.R.drawable.ic_media_next)); count++ }
        val compact = (0 until count).toList().toIntArray()
        builder.setStyle(Notification.MediaStyle().setMediaSession(session.sessionToken).setShowActionsInCompactView(*compact))
        val notification = builder.build()
        if (playing) startForeground(NOTIFICATION, notification) else {
            stopForeground(false)
            (getSystemService(NOTIFICATION_SERVICE) as NotificationManager).notify(NOTIFICATION, notification)
        }
    }
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action != null) emit?.invoke(intent.action!!, 0)
        else if (intent != null) {
            val extras = intent.extras ?: android.os.Bundle()
            @Suppress("DEPRECATION")
            applyState(extras.keySet().associateWith { extras.get(it) })
        }
        return START_NOT_STICKY
    }
    override fun onBind(intent: Intent?): IBinder? = null
    override fun onDestroy() {
        instance = null
        if (Build.VERSION.SDK_INT >= 26) focusRequest?.let { audio.abandonAudioFocusRequest(it) }
        else { @Suppress("DEPRECATION") audio.abandonAudioFocus(focusListener) }
        session.release()
        stopForeground(true)
        super.onDestroy()
    }
}
