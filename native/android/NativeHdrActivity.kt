package xyz.irinsho.irinsho_app

import android.app.Activity
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.SurfaceView
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.TextView
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.ui.PlayerView

/** Direct Android SurfaceView output for HDR sources on supported devices. */
@UnstableApi
class NativeHdrActivity : Activity() {
    private var player: ExoPlayer? = null
    private lateinit var status: TextView
    private var resumeOnReturn = true

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        @Suppress("DEPRECATION")
        window.decorView.systemUiVisibility = 5894
        val root = FrameLayout(this).apply { setBackgroundColor(0xff000000.toInt()) }
        val video = PlayerView(this).apply {
            useController = true
            setShowBuffering(PlayerView.SHOW_BUFFERING_WHEN_PLAYING)
        }
        root.addView(video, FrameLayout.LayoutParams(-1, -1))
        status = TextView(this).apply {
            setTextColor(0xffffffff.toInt())
            setBackgroundColor(0xb0000000.toInt())
            textSize = 12f
            setPadding(20, 12, 20, 12)
            text = "原生播放 · 检查画面格式"
        }
        root.addView(status, FrameLayout.LayoutParams(-2, -2, Gravity.TOP or Gravity.START))
        val close = TextView(this).apply {
            text = "返回"
            textSize = 14f
            setTextColor(0xffffffff.toInt())
            setBackgroundColor(0xb0000000.toInt())
            setPadding(24, 12, 24, 12)
            setOnClickListener { finish() }
        }
        root.addView(close, FrameLayout.LayoutParams(-2, -2, Gravity.TOP or Gravity.END))
        setContentView(root)
        val url = intent.getStringExtra("url") ?: return finish()
        val exo = ExoPlayer.Builder(this).build()
        player = exo
        video.player = exo
        // PlayerView defaults to SurfaceView, which supports HDR output.
        exo.addListener(object : Player.Listener {
            override fun onTracksChanged(tracks: androidx.media3.common.Tracks) {
                val transfer = exo.videoFormat?.colorInfo?.colorTransfer
                val hdr = transfer == C.COLOR_TRANSFER_ST2084 || transfer == C.COLOR_TRANSFER_HLG
                @Suppress("DEPRECATION")
                val capable = Build.VERSION.SDK_INT >= 24 &&
                    windowManager.defaultDisplay.hdrCapabilities.supportedHdrTypes.isNotEmpty()
                status.text = when {
                    hdr && capable -> "HDR 源 · 设备报告支持 HDR"
                    hdr -> "HDR 源 · 设备未报告 HDR 支持"
                    else -> "原生播放 · SDR / 格式未知"
                }
            }
            override fun onPlayerError(error: androidx.media3.common.PlaybackException) {
                status.text = "原生播放器无法解码此视频"
            }
        })
        exo.setMediaItem(MediaItem.fromUri(url))
        exo.seekTo(intent.getLongExtra("position", 0L).coerceAtLeast(0L))
        exo.prepare()
        exo.playWhenReady = true
    }

    override fun onPause() {
        resumeOnReturn = player?.playWhenReady ?: false
        player?.pause()
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        if (resumeOnReturn) player?.play()
    }

    override fun finish() {
        setResult(RESULT_OK, Intent().putExtra("position", player?.currentPosition ?: 0L))
        super.finish()
    }

    override fun onDestroy() {
        player?.release()
        player = null
        super.onDestroy()
    }
}
