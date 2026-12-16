package com.nholm.melopii.service

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadata
import android.media.MediaMetadataRetriever
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.IBinder
import com.nholm.melopii.MainActivity
import com.nholm.melopii.R

class MelopiiService : Service() {
    companion object {
        private const val CHANNEL_ID = "melopii_playback"
        private const val NOTIF_ID = 5001
        private const val ACTION_PREV = "com.nholm.melopii.ACTION_PREV"
        private const val ACTION_PLAY_PAUSE = "com.nholm.melopii.ACTION_PLAY_PAUSE"
        private const val ACTION_NEXT = "com.nholm.melopii.ACTION_NEXT"
    }

    private var mediaSession: MediaSession? = null
    private var lastArtPath: String? = null
    private var lastArtBitmap: Bitmap? = null

    override fun onCreate() {
        super.onCreate()
        val nm = getSystemService(NotificationManager::class.java)
        val ch = NotificationChannel(
            CHANNEL_ID,
            "Melopii Playback",
            NotificationManager.IMPORTANCE_LOW
        )
        nm.createNotificationChannel(ch)

        mediaSession = MediaSession(this, "MelopiiSession").apply {
            isActive = true
            setCallback(object : MediaSession.Callback() {
                override fun onPlay() = broadcastAction("play_pause")
                override fun onPause() = broadcastAction("play_pause")
                override fun onSkipToNext() = broadcastAction("next")
                override fun onSkipToPrevious() = broadcastAction("prev")
                override fun onSeekTo(pos: Long) {
                    sendBroadcast(Intent("com.nholm.melopii.MEDIA_ACTION").apply {
                        setPackage(packageName)
                        putExtra("action", "seek")
                        putExtra("posMs", pos)
                    })
                }
            })
        }
    }

    private fun broadcastAction(action: String) {
        sendBroadcast(Intent("com.nholm.melopii.MEDIA_ACTION").apply {
            setPackage(packageName)
            putExtra("action", action)
        })
    }

    private fun actionPendingIntent(act: String, reqCode: Int): PendingIntent {
        val intent = Intent(this, MelopiiService::class.java).apply { action = act }
        return PendingIntent.getService(
            this, reqCode, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_PREV -> { broadcastAction("prev"); return START_STICKY }
            ACTION_PLAY_PAUSE -> { broadcastAction("play_pause"); return START_STICKY }
            ACTION_NEXT -> { broadcastAction("next"); return START_STICKY }
        }

        val title = intent?.getStringExtra("title") ?: "Melopii"
        val artist = intent?.getStringExtra("artist") ?: "Nholm Rust DSP Engine"
        val playing = intent?.getBooleanExtra("playing", false) ?: false
        val path = intent?.getStringExtra("path")
        val durationMs = intent?.getLongExtra("durationMs", -1L) ?: -1L
        val posMs = intent?.getLongExtra("posMs", -1L) ?: -1L

        if (path != null && path != lastArtPath) {
            lastArtPath = path
            lastArtBitmap = loadArtBitmap(path)
        } else if (path == null) {
            lastArtPath = null
            lastArtBitmap = null
        }

        mediaSession?.apply {
            val meta = MediaMetadata.Builder()
                .putString(MediaMetadata.METADATA_KEY_TITLE, title)
                .putString(MediaMetadata.METADATA_KEY_ARTIST, artist)
            if (durationMs > 0) meta.putLong(MediaMetadata.METADATA_KEY_DURATION, durationMs)
            lastArtBitmap?.let { meta.putBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART, it) }
            setMetadata(meta.build())
            setPlaybackState(
                PlaybackState.Builder()
                    .setActions(
                        PlaybackState.ACTION_PLAY or
                            PlaybackState.ACTION_PAUSE or
                            PlaybackState.ACTION_PLAY_PAUSE or
                            PlaybackState.ACTION_SEEK_TO or
                            PlaybackState.ACTION_SKIP_TO_NEXT or
                            PlaybackState.ACTION_SKIP_TO_PREVIOUS
                    )
                    .setState(
                        if (playing) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED,
                        if (posMs >= 0) posMs else PlaybackState.PLAYBACK_POSITION_UNKNOWN,
                        1.0f
                    )
                    .build()
            )
        }

        val launchIntent = Intent(this, MainActivity::class.java)
        val pi = PendingIntent.getActivity(
            this, 0, launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = Notification.Builder(this, CHANNEL_ID)
            .setContentTitle(title)
            .setContentText(artist)
            .setSmallIcon(R.drawable.ic_tile_melopii)
            .setLargeIcon(lastArtBitmap)
            .setContentIntent(pi)
            .setOngoing(playing)
            .addAction(Notification.Action.Builder(android.R.drawable.ic_media_previous, "Prev", actionPendingIntent(ACTION_PREV, 1)).build())
            .addAction(
                Notification.Action.Builder(
                    if (playing) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play,
                    if (playing) "Pause" else "Play",
                    actionPendingIntent(ACTION_PLAY_PAUSE, 2)
                ).build()
            )
            .addAction(Notification.Action.Builder(android.R.drawable.ic_media_next, "Next", actionPendingIntent(ACTION_NEXT, 3)).build())

        mediaSession?.sessionToken?.let { token ->
            builder.style = Notification.MediaStyle()
                .setMediaSession(token)
                .setShowActionsInCompactView(0, 1, 2)
        }

        startForeground(NOTIF_ID, builder.build())
        return START_STICKY
    }

    override fun onDestroy() {
        mediaSession?.release()
        mediaSession = null
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun loadArtBitmap(path: String): Bitmap? {
        val customFile = java.io.File(java.io.File(filesDir, "custom_covers"), "${path.hashCode()}.jpg")
        if (customFile.exists()) {
            runCatching { BitmapFactory.decodeFile(customFile.absolutePath) }.getOrNull()?.let { return it }
        }
        val mmr = MediaMetadataRetriever()
        return try {
            mmr.setDataSource(path)
            val data = mmr.embeddedPicture ?: return null
            val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(data, 0, data.size, opts)
            var sample = 1
            while (opts.outWidth / sample > 512 || opts.outHeight / sample > 512) {
                sample *= 2
            }
            BitmapFactory.Options().run {
                inSampleSize = sample
                BitmapFactory.decodeByteArray(data, 0, data.size, this)
            }
        } catch (_: Exception) {
            null
        } finally {
            try { mmr.release() } catch (_: Exception) {}
        }
    }
}
