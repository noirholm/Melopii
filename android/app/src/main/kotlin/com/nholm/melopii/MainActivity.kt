package com.nholm.melopii

import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.AudioPlaybackConfiguration
import android.media.MediaMetadataRetriever
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.view.WindowManager
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import org.json.JSONArray
import org.json.JSONObject
import com.nholm.melopii.service.MelopiiService
import com.nholm.melopii.widget.BaseMelopiiWidgetProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        init {
            try {
                System.loadLibrary("c++_shared")
                System.loadLibrary("melopii_engine")
            } catch (_: Throwable) {}
        }
    }

    private val CHANNEL = "com.nholm.melopii/system"
    private var methodChannel: MethodChannel? = null
    private lateinit var autoEqHelper: AutoEqHelper
    private lateinit var visPackHelper: VisPackHelper
    private lateinit var onlineMusicHelper: OnlineMusicHelper
    private val globalDspHelper = GlobalDspHelper.instance
    private var pendingLyricsResult: MethodChannel.Result? = null
    private var pendingCoverResult: MethodChannel.Result? = null
    private var pendingCoverPath: String? = null
    private val REQ_PICK_LYRICS = 7001
    private val REQ_PICK_COVER = 7002

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_PICK_LYRICS) {
            val res = pendingLyricsResult
            pendingLyricsResult = null
            val uri = if (resultCode == RESULT_OK) data?.data else null
            if (res == null) return
            if (uri == null) {
                res.success(null)
                return
            }
            try {
                val text = contentResolver.openInputStream(uri)?.bufferedReader(Charsets.UTF_8)?.readText()
                res.success(text)
            } catch (_: Exception) {
                res.success(null)
            }
        } else if (requestCode == REQ_PICK_COVER) {
            val res = pendingCoverResult
            val targetPath = pendingCoverPath
            pendingCoverResult = null
            pendingCoverPath = null
            val uri = if (resultCode == RESULT_OK) data?.data else null
            if (res == null) return
            if (uri == null || targetPath == null) {
                res.success(null)
                return
            }
            try {
                val bytes = contentResolver.openInputStream(uri)?.use { it.readBytes() }
                if (bytes != null && bytes.isNotEmpty()) {
                    val dir = File(filesDir, "custom_covers").apply { if (!exists()) mkdirs() }
                    File(dir, "${targetPath.hashCode()}.jpg").writeBytes(bytes)
                    res.success(bytes)
                } else {
                    res.success(null)
                }
            } catch (_: Exception) {
                res.success(null)
            }
        }
    }

    private val mediaActionReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            val action = intent?.getStringExtra("action") ?: return
            methodChannel?.invokeMethod("onMediaAction", action)
        }
    }

    private val audioRouteReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            when (intent?.action) {
                AudioManager.ACTION_AUDIO_BECOMING_NOISY ->
                    methodChannel?.invokeMethod("onAudioEvent", "becoming_noisy")
                Intent.ACTION_HEADSET_PLUG -> {
                    if (intent.getIntExtra("state", 0) == 1) {
                        methodChannel?.invokeMethod("onAudioEvent", "headset_connected")
                    }
                }
                "android.bluetooth.a2dp.profile.action.CONNECTION_STATE_CHANGED" -> {
                    val state = intent.getIntExtra("android.bluetooth.profile.extra.STATE", -1)
                    if (state == 2) {
                        methodChannel?.invokeMethod("onAudioEvent", "bluetooth_connected")
                    }
                }
            }
        }
    }

    private var focusRequest: AudioFocusRequest? = null
    private val focusListener = AudioManager.OnAudioFocusChangeListener { change ->
        when (change) {
            AudioManager.AUDIOFOCUS_LOSS,
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT ->
                methodChannel?.invokeMethod("onAudioEvent", "focus_loss")
            AudioManager.AUDIOFOCUS_GAIN ->
                methodChannel?.invokeMethod("onAudioEvent", "focus_gain")
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        autoEqHelper = AutoEqHelper(this)
        visPackHelper = VisPackHelper(this)
        onlineMusicHelper = OnlineMusicHelper(this)

        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel = ch

        val filter = IntentFilter("com.nholm.melopii.MEDIA_ACTION")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(mediaActionReceiver, filter, RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("DEPRECATION")
            registerReceiver(mediaActionReceiver, filter)
        }

        val routeFilter = IntentFilter().apply {
            addAction(AudioManager.ACTION_AUDIO_BECOMING_NOISY)
            addAction(Intent.ACTION_HEADSET_PLUG)
            addAction("android.bluetooth.a2dp.profile.action.CONNECTION_STATE_CHANGED")
        }
        registerReceiver(audioRouteReceiver, routeFilter)

        val am = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        if (am != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val h = Handler(Looper.getMainLooper())
            am.registerAudioDeviceCallback(object : AudioDeviceCallback() {
                override fun onAudioDevicesAdded(addedDevices: Array<out AudioDeviceInfo>?) {
                    methodChannel?.invokeMethod("onSmartAudioContext", globalDspHelper.detectAudioContext(this@MainActivity))
                }
                override fun onAudioDevicesRemoved(removedDevices: Array<out AudioDeviceInfo>?) {
                    methodChannel?.invokeMethod("onSmartAudioContext", globalDspHelper.detectAudioContext(this@MainActivity))
                }
            }, h)
            am.registerAudioPlaybackCallback(object : AudioManager.AudioPlaybackCallback() {
                override fun onPlaybackConfigChanged(configs: MutableList<AudioPlaybackConfiguration>?) {
                    methodChannel?.invokeMethod("onSmartAudioContext", globalDspHelper.detectAudioContext(this@MainActivity))
                }
            }, h)
        }

        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "scanAudioTracks" -> result.success(scanMediaStore())
                "getAlbumArt" -> {
                    val path = call.argument<String>("path")
                    if (path != null && (path.startsWith("http://") || path.startsWith("https://"))) {
                        Thread {
                            val bytes = onlineMusicHelper.fetchRemoteArt(path)
                            runOnUiThread { result.success(bytes) }
                        }.start()
                    } else {
                        result.success(if (path != null) extractAlbumArt(path) else null)
                    }
                }
                "getOnlineHomeFeed" -> {
                    Thread {
                        val feed = onlineMusicHelper.getHomeFeed()
                        runOnUiThread { result.success(feed) }
                    }.start()
                }
                "searchOnlineMusic" -> {
                    val query = call.argument<String>("query") ?: ""
                    val limit = call.argument<Int>("limit") ?: 25
                    Thread {
                        val list = onlineMusicHelper.searchOnline(query, limit)
                        runOnUiThread { result.success(list) }
                    }.start()
                }
                "resolveOnlineAudio" -> {
                    val videoId = call.argument<String>("videoId") ?: ""
                    val fallbackQuery = call.argument<String>("fallbackQuery") ?: ""
                    Thread {
                        val localPath = onlineMusicHelper.resolveAndCacheAudio(videoId, fallbackQuery)
                        runOnUiThread { result.success(localPath) }
                    }.start()
                }
                "fetchRemoteArt" -> {
                    val url = call.argument<String>("url") ?: ""
                    Thread {
                        val bytes = onlineMusicHelper.fetchRemoteArt(url)
                        runOnUiThread { result.success(bytes) }
                    }.start()
                }
                "downloadOnlineTrack" -> {
                    val videoId = call.argument<String>("videoId") ?: ""
                    val title = call.argument<String>("title") ?: "Track"
                    val artist = call.argument<String>("artist") ?: "Melopii"
                    Thread {
                        val saved = onlineMusicHelper.downloadOnlineTrack(videoId, title, artist)
                        runOnUiThread { result.success(saved) }
                    }.start()
                }
                "getRelatedOnlineTracks" -> {
                    val videoId = call.argument<String>("videoId") ?: ""
                    val limit = call.argument<Int>("limit") ?: 12
                    Thread {
                        val list = onlineMusicHelper.getRelatedOnlineTracks(videoId, limit)
                        runOnUiThread { result.success(list) }
                    }.start()
                }
                "importSpotifyPlaylist" -> {
                    val url = call.argument<String>("url") ?: ""
                    Thread {
                        try {
                            val res = onlineMusicHelper.importSpotifyPlaylist(url) { matched, total ->
                                runOnUiThread {
                                    methodChannel?.invokeMethod("onSpotifyImportProgress", mapOf("matched" to matched, "total" to total))
                                }
                            }
                            runOnUiThread { result.success(res) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("SPOTIFY_IMPORT", e.message ?: "Import failed", null) }
                        }
                    }.start()
                }
                "startMediaService" -> {
                    val title = call.argument<String>("title") ?: "SoundWebs"
                    val artist = call.argument<String>("artist") ?: "Nholm Audio Engine"
                    val playing = call.argument<Boolean>("playing") ?: false
                    val path = call.argument<String>("path")
                    val durationMs = (call.argument<Number>("durationMs")?.toLong()) ?: -1L
                    val posMs = (call.argument<Number>("posMs")?.toLong()) ?: -1L
                    val intent = Intent(this, MelopiiService::class.java).apply {
                        putExtra("title", title)
                        putExtra("artist", artist)
                        putExtra("playing", playing)
                        if (path != null) putExtra("path", path)
                        if (durationMs > 0) putExtra("durationMs", durationMs)
                        if (posMs >= 0) putExtra("posMs", posMs)
                    }
                    startForegroundService(intent)
                    BaseMelopiiWidgetProvider.updatePlaybackState(this, title, artist, playing, path)
                    result.success(true)
                }
                "updateWidgets" -> {
                    val style = call.argument<String>("style") ?: "frost"
                    val corner = call.argument<Double>("cornerRadius") ?: 26.0
                    val opacity = call.argument<Double>("opacity") ?: 0.85
                    val showArt = call.argument<Boolean>("showArt") ?: true
                    val showProgress = call.argument<Boolean>("showProgress") ?: true
                    val showControls = call.argument<Boolean>("showControls") ?: true
                    val accent = (call.argument<Number>("accentArgb")?.toInt()) ?: 0xFFC5C0FF.toInt()
                    BaseMelopiiWidgetProvider.saveConfigAndUpdate(this, style, corner, opacity, showArt, showProgress, showControls, accent)
                    result.success(true)
                }
                "getInstalledMediaApps" -> {
                    Thread {
                        val pm = packageManager
                        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
                        val resolved = pm.queryIntentActivities(intent, 0)
                        val seen = HashSet<String>()
                        val apps = resolved.mapNotNull { ri ->
                            val pkg = ri.activityInfo?.packageName ?: return@mapNotNull null
                            if (pkg == packageName || !seen.add(pkg)) return@mapNotNull null
                            val label = ri.loadLabel(pm)?.toString()?.trim().orEmpty().ifEmpty { pkg }
                            mapOf("package" to pkg, "label" to label)
                        }.sortedBy { it["label"]?.lowercase() }
                        runOnUiThread { result.success(apps) }
                    }.start()
                }
                "setCallRingBoost" -> {
                    val enable = call.argument<Boolean>("enable") ?: false
                    setCallRingBoostSafe(enable)
                    result.success(true)
                }
                "setDeviceBoosts" -> {
                    val callBoost = call.argument<Boolean>("callBoost") ?: false
                    val ringBoost = call.argument<Boolean>("ringBoost") ?: false
                    setDeviceBoostsSafe(callBoost, ringBoost)
                    result.success(true)
                }
                "getSmartAudioContext" -> result.success(globalDspHelper.detectAudioContext(this))
                "getAudioSystemInfo" -> result.success(getAudioSystemInfo())
                "setMusicVolume" -> {
                    val percent = (call.argument<Double>("percent") ?: 75.0).coerceIn(0.0, 100.0)
                    setMusicVolumePercent(percent)
                    result.success(true)
                }
                "searchAutoEq" -> {
                    val q = call.argument<String>("query") ?: ""
                    result.success(autoEqHelper.search(q, 50))
                }
                "decodeAutoEq" -> {
                    val id = call.argument<Int>("id") ?: -1
                    result.success(autoEqHelper.decodeBands(id))
                }
                "listVisPresets" -> result.success(visPackHelper.listInstalledPresets())
                "loadVisPreset" -> {
                    val pkg = call.argument<String>("package") ?: ""
                    val file = call.argument<String>("file") ?: ""
                    result.success(visPackHelper.parseMilkPreset(pkg, file))
                }
                "applyGlobalDsp" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    val bands = call.argument<List<Double>>("bands") ?: List(10) { 0.0 }
                    val bass = call.argument<Int>("bassStrength") ?: 0
                    val virt = call.argument<Int>("virtualizerStrength") ?: 0
                    val loud = call.argument<Int>("loudnessMb") ?: 0
                    val reverbPreset = call.argument<Int>("reverbPreset") ?: 0
                    globalDspHelper.applyGlobal(enabled, bands, bass, virt, loud, reverbPreset)
                    getSharedPreferences("melopii_widget", Context.MODE_PRIVATE).edit()
                        .putBoolean("global_fx_enabled", enabled)
                        .putString("global_bands", JSONArray(bands).toString())
                        .putInt("global_bass", bass)
                        .putInt("global_virt", virt)
                        .putInt("global_loud", loud)
                        .putInt("global_rev", reverbPreset)
                        .apply()
                    result.success(true)
                }
                "isLauncherIconVisible" -> {
                    val cn = ComponentName(this, "com.nholm.melopii.LauncherAlias")
                    val state = packageManager.getComponentEnabledSetting(cn)
                    result.success(state != PackageManager.COMPONENT_ENABLED_STATE_DISABLED)
                }
                "setLauncherIconVisible" -> {
                    val visible = call.argument<Boolean>("visible") ?: true
                    val cn = ComponentName(this, "com.nholm.melopii.LauncherAlias")
                    packageManager.setComponentEnabledSetting(
                        cn,
                        if (visible) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                        else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                        PackageManager.DONT_KILL_APP
                    )
                    result.success(true)
                }
                "getLyrics" -> {
                    val path = call.argument<String>("path")
                    result.success(if (path != null) readLyricsForTrack(path) else null)
                }
                "fetchOnlineLyrics" -> {
                    val title = call.argument<String>("title") ?: ""
                    val artist = call.argument<String>("artist") ?: ""
                    val album = call.argument<String>("album") ?: ""
                    val durationSec = call.argument<Int>("durationSec") ?: 0
                    Thread {
                        val lyrics = fetchOnlineLyricsNet(title, artist, album, durationSec)
                        runOnUiThread { result.success(lyrics) }
                    }.start()
                }
                "saveLyricsLrc" -> {
                    val path = call.argument<String>("path") ?: ""
                    val lyrics = call.argument<String>("lyrics") ?: ""
                    saveLyricsLrc(path, lyrics)
                    result.success(true)
                }
                "pickLyricsFile" -> {
                    pendingLyricsResult = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "*/*"
                    }
                    @Suppress("DEPRECATION")
                    startActivityForResult(intent, REQ_PICK_LYRICS)
                }
                "pickCoverImage" -> {
                    pendingCoverResult = result
                    pendingCoverPath = call.argument<String>("path")
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "image/*"
                    }
                    @Suppress("DEPRECATION")
                    startActivityForResult(intent, REQ_PICK_COVER)
                }
                "loadTagOverrides" -> {
                    val f = File(filesDir, "tag_overrides.json")
                    result.success(if (f.exists()) f.readText() else "{}")
                }
                "saveTrackMetadata" -> {
                    val path = call.argument<String>("path") ?: ""
                    val title = call.argument<String>("title") ?: ""
                    val artist = call.argument<String>("artist") ?: ""
                    val album = call.argument<String>("album") ?: ""
                    val genre = call.argument<String>("genre") ?: ""
                    val f = File(filesDir, "tag_overrides.json")
                    val root = if (f.exists()) runCatching { JSONObject(f.readText()) }.getOrElse { JSONObject() } else JSONObject()
                    if (path.isNotEmpty()) {
                        root.put(path, JSONObject().apply {
                            put("title", title)
                            put("artist", artist)
                            put("album", album)
                            put("genre", genre)
                        })
                        f.writeText(root.toString())
                    }
                    result.success(true)
                }
                "loadUserPresets" -> result.success(loadUserPresets())
                "saveUserPreset" -> {
                    val name = call.argument<String>("name") ?: "Custom"
                    val preamp = call.argument<Double>("preamp") ?: 0.0
                    val bands = call.argument<List<Double>>("bands") ?: List(10) { 0.0 }
                    saveUserPreset(name, preamp, bands)
                    result.success(true)
                }
                "deleteUserPreset" -> {
                    val name = call.argument<String>("name") ?: ""
                    deleteUserPreset(name)
                    result.success(true)
                }
                "saveSettingsJson" -> {
                    val json = call.argument<String>("json") ?: "{}"
                    getSharedPreferences("soundwebs_prefs", MODE_PRIVATE).edit().putString("state", json).apply()
                    result.success(true)
                }
                "loadSettingsJson" -> {
                    val json = getSharedPreferences("soundwebs_prefs", MODE_PRIVATE).getString("state", null)
                    result.success(json)
                }
                "loadPlaylistsJson" -> {
                    val f = File(filesDir, "playlists.json")
                    result.success(if (f.exists()) f.readText() else "[]")
                }
                "savePlaylistsJson" -> {
                    val json = call.argument<String>("json") ?: "[]"
                    File(filesDir, "playlists.json").writeText(json)
                    result.success(true)
                }
                "setKeepScreenOn" -> {
                    val enable = call.argument<Boolean>("enable") ?: false
                    runOnUiThread {
                        if (enable) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                    result.success(true)
                }
                "requestAudioFocus" -> {
                    val am = getSystemService(AUDIO_SERVICE) as AudioManager
                    val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                        .setAudioAttributes(
                            AudioAttributes.Builder()
                                .setUsage(AudioAttributes.USAGE_MEDIA)
                                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                                .build()
                        )
                        .setOnAudioFocusChangeListener(focusListener)
                        .build()
                    focusRequest = req
                    val res = am.requestAudioFocus(req)
                    result.success(res == AudioManager.AUDIOFOCUS_REQUEST_GRANTED)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        try { unregisterReceiver(mediaActionReceiver) } catch (_: Exception) {}
        try { unregisterReceiver(audioRouteReceiver) } catch (_: Exception) {}
        try {
            focusRequest?.let { (getSystemService(AUDIO_SERVICE) as AudioManager).abandonAudioFocusRequest(it) }
        } catch (_: Exception) {}
        globalDspHelper.release()
        super.onDestroy()
    }

    private fun extractAlbumArt(path: String): ByteArray? {
        val customFile = File(File(filesDir, "custom_covers"), "${path.hashCode()}.jpg")
        if (customFile.exists()) {
            runCatching { return customFile.readBytes() }
        }
        val mmr = MediaMetadataRetriever()
        return try {
            mmr.setDataSource(path)
            mmr.embeddedPicture
        } catch (_: Exception) {
            null
        } finally {
            try { mmr.release() } catch (_: Exception) {}
        }
    }

    private fun getAudioSystemInfo(): Map<String, Any> {
        val am = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            ?: return mapOf("output" to "Speaker", "volumePercent" to 75.0, "ringerMode" to 2)
        val cur = am.getStreamVolume(AudioManager.STREAM_MUSIC)
        val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
        val volPct = (cur.toDouble() / max.toDouble()) * 100.0

        var outName = "Phone Speaker"
        try {
            val devices = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
            for (d in devices) {
                when (d.type) {
                    AudioDeviceInfo.TYPE_BLUETOOTH_A2DP -> {
                        outName = d.productName?.toString()?.takeIf { it.isNotBlank() } ?: "Bluetooth Audio"
                        break
                    }
                    AudioDeviceInfo.TYPE_USB_HEADSET, AudioDeviceInfo.TYPE_USB_DEVICE -> {
                        outName = d.productName?.toString()?.takeIf { it.isNotBlank() } ?: "USB DAC / Headset"
                        break
                    }
                    AudioDeviceInfo.TYPE_WIRED_HEADPHONES, AudioDeviceInfo.TYPE_WIRED_HEADSET -> {
                        outName = "Wired Headphones"
                        break
                    }
                }
            }
        } catch (_: Exception) {}

        return mapOf(
            "output" to outName,
            "volumePercent" to volPct,
            "ringerMode" to am.ringerMode
        )
    }

    private fun setMusicVolumePercent(percent: Double) {
        val am = getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        try {
            val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
            val target = Math.round((percent / 100.0) * max).toInt().coerceIn(0, max)
            am.setStreamVolume(AudioManager.STREAM_MUSIC, target, 0)
        } catch (_: Exception) {}
    }

    private fun setCallRingBoostSafe(enable: Boolean) {
        setDeviceBoostsSafe(enable, enable)
    }

    private fun setDeviceBoostsSafe(callBoost: Boolean, ringBoost: Boolean) {
        val am = getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        try {
            if (callBoost) {
                val maxCall = am.getStreamMaxVolume(AudioManager.STREAM_VOICE_CALL)
                am.setStreamVolume(AudioManager.STREAM_VOICE_CALL, maxCall, 0)
            }
            if (ringBoost && am.ringerMode == AudioManager.RINGER_MODE_NORMAL) {
                val maxRing = am.getStreamMaxVolume(AudioManager.STREAM_RING)
                am.setStreamVolume(AudioManager.STREAM_RING, maxRing, 0)
            }
        } catch (_: Exception) {}
    }

    private fun scanMediaStore(): List<Map<String, Any>> {
        val list = mutableListOf<Map<String, Any>>()
        val uri = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        val proj = arrayOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.DATA
        )
        val sel = "${MediaStore.Audio.Media.IS_MUSIC} != 0"
        val sort = "${MediaStore.Audio.Media.TITLE} ASC"
        contentResolver.query(uri, proj, sel, null, sort)?.use { c ->
            val idIdx = c.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
            val titleIdx = c.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
            val artistIdx = c.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
            val albumIdx = c.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM)
            val durIdx = c.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)
            val dataIdx = c.getColumnIndexOrThrow(MediaStore.Audio.Media.DATA)
            while (c.moveToNext()) {
                val path = c.getString(dataIdx) ?: continue
                val folder = path.substringBeforeLast('/', "Internal")
                list.add(
                    mapOf(
                        "id" to c.getLong(idIdx),
                        "title" to (c.getString(titleIdx) ?: "Unknown"),
                        "artist" to (c.getString(artistIdx) ?: "Unknown Artist"),
                        "album" to (c.getString(albumIdx) ?: "Unknown Album"),
                        "durationMs" to c.getLong(durIdx),
                        "path" to path,
                        "folder" to folder
                    )
                )
            }
        }
        return list
    }

    private fun readLyricsForTrack(path: String): String? {
        return try {
            val cached = File(File(filesDir, "lyrics"), "${path.hashCode()}.lrc")
            if (cached.exists() && cached.isFile) {
                val t = cached.readText(Charsets.UTF_8).trim()
                if (t.isNotEmpty()) return t
            }
            val f = File(path)
            val base = f.absolutePath.substringBeforeLast('.')
            for (ext in listOf("lrc", "txt")) {
                val sidecar = File("$base.$ext")
                if (sidecar.exists() && sidecar.isFile && sidecar.length() < 512_000) {
                    val text = sidecar.readText(Charsets.UTF_8).trim()
                    if (text.isNotEmpty()) return text
                }
            }
            // Also check ID3 USLT/lyrics frame lightly in first 512KB if mp3
            if (path.endsWith(".mp3", ignoreCase = true) && f.exists()) {
                val bytes = f.inputStream().use { inp ->
                    val buf = ByteArray(minOf(f.length(), 512_000L).toInt())
                    val n = inp.read(buf)
                    if (n > 0) buf.copyOf(n) else ByteArray(0)
                }
                val marker = "USLT".toByteArray(Charsets.US_ASCII)
                val idx = indexOfBytes(bytes, marker)
                if (idx >= 0 && idx + 14 < bytes.size) {
                    val size = ((bytes[idx + 4].toInt() and 0xFF) shl 24) or
                        ((bytes[idx + 5].toInt() and 0xFF) shl 16) or
                        ((bytes[idx + 6].toInt() and 0xFF) shl 8) or
                        (bytes[idx + 7].toInt() and 0xFF)
                    if (size in 5..200_000 && idx + 10 + size <= bytes.size) {
                        val raw = String(bytes, idx + 14, size - 4, Charsets.UTF_8)
                        val cleaned = raw.replace(Regex("[\\x00-\\x08\\x0B-\\x1F]"), "").trim()
                        if (cleaned.length > 8) return cleaned
                    }
                }
            }
            null
        } catch (_: Exception) {
            null
        }
    }

    private fun indexOfBytes(haystack: ByteArray, needle: ByteArray): Int {
        outer@ for (i in 0..(haystack.size - needle.size)) {
            for (j in needle.indices) {
                if (haystack[i + j] != needle[j]) continue@outer
            }
            return i
        }
        return -1
    }

    private fun saveLyricsLrc(path: String, lyrics: String) {
        try {
            val dir = File(filesDir, "lyrics")
            if (!dir.exists()) dir.mkdirs()
            File(dir, "${path.hashCode()}.lrc").writeText(lyrics, Charsets.UTF_8)
        } catch (_: Exception) {}
    }

    private fun fetchOnlineLyricsNet(title: String, artist: String, album: String, durationSec: Int): String? {
        val cleanTitle = title.replace(Regex("\\s*[\\(\\[].*?[\\)\\]]"), "").trim()
        val cleanArtist = artist.replace(Regex("(?i)<unknown>|unknown artist"), "").trim()
        fun httpGet(urlStr: String): String? {
            return try {
                val conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
                    connectTimeout = 6000
                    readTimeout = 6000
                    setRequestProperty("User-Agent", "SoundWebs/5.0")
                }
                if (conn.responseCode == 200) conn.inputStream.bufferedReader().readText() else null
            } catch (_: Exception) { null }
        }
        val tEnc = URLEncoder.encode(cleanTitle, "UTF-8")
        val aEnc = URLEncoder.encode(cleanArtist, "UTF-8")
        val albEnc = URLEncoder.encode(album, "UTF-8")
        if (cleanTitle.isNotEmpty() && cleanArtist.isNotEmpty()) {
            val raw = httpGet("https://lrclib.net/api/get?artist_name=$aEnc&track_name=$tEnc&album_name=$albEnc&duration=$durationSec")
            if (raw != null) {
                val o = JSONObject(raw)
                val synced = o.optString("syncedLyrics", "").trim()
                if (synced.isNotEmpty()) return synced
                val plain = o.optString("plainLyrics", "").trim()
                if (plain.isNotEmpty()) return plain
            }
        }
        val q = URLEncoder.encode("$cleanArtist $cleanTitle".trim(), "UTF-8")
        val searchRaw = httpGet("https://lrclib.net/api/search?q=$q") ?: return null
        val arr = JSONArray(searchRaw)
        if (arr.length() > 0) {
            val o = arr.getJSONObject(0)
            val synced = o.optString("syncedLyrics", "").trim()
            if (synced.isNotEmpty()) return synced
            val plain = o.optString("plainLyrics", "").trim()
            if (plain.isNotEmpty()) return plain
        }
        return null
    }

    private fun userPresetsFile(): File = File(filesDir, "user_presets.json")

    private fun loadUserPresets(): List<Map<String, Any>> {
        val f = userPresetsFile()
        if (!f.exists()) return emptyList()
        return try {
            val arr = JSONArray(f.readText())
            val out = mutableListOf<Map<String, Any>>()
            for (i in 0 until arr.length()) {
                val o = arr.getJSONObject(i)
                val bArr = o.getJSONArray("bands")
                val bands = MutableList(10) { idx -> if (idx < bArr.length()) bArr.getDouble(idx) else 0.0 }
                out.add(
                    mapOf(
                        "name" to o.getString("name"),
                        "preamp" to o.optDouble("preamp", 0.0),
                        "bands" to bands
                    )
                )
            }
            out
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun saveUserPreset(name: String, preamp: Double, bands: List<Double>) {
        val current = loadUserPresets().filter { it["name"] != name }.toMutableList()
        current.add(mapOf("name" to name, "preamp" to preamp, "bands" to bands))
        val arr = JSONArray()
        for (p in current) {
            val o = JSONObject()
            o.put("name", p["name"])
            o.put("preamp", p["preamp"])
            val bArr = JSONArray()
            @Suppress("UNCHECKED_CAST")
            for (b in (p["bands"] as List<Double>)) bArr.put(b)
            o.put("bands", bArr)
            arr.put(o)
        }
        userPresetsFile().writeText(arr.toString())
    }

    private fun deleteUserPreset(name: String) {
        val current = loadUserPresets().filter { it["name"] != name }
        val arr = JSONArray()
        for (p in current) {
            val o = JSONObject()
            o.put("name", p["name"])
            o.put("preamp", p["preamp"])
            val bArr = JSONArray()
            @Suppress("UNCHECKED_CAST")
            for (b in (p["bands"] as List<Double>)) bArr.put(b)
            o.put("bands", bArr)
            arr.put(o)
        }
        userPresetsFile().writeText(arr.toString())
    }
}
