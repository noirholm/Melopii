package com.nholm.melopii

import android.app.ActivityManager
import android.app.usage.UsageStatsManager
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.audiofx.BassBoost
import android.media.audiofx.DynamicsProcessing
import android.media.audiofx.Equalizer
import android.media.audiofx.LoudnessEnhancer
import android.media.audiofx.PresetReverb
import android.media.audiofx.Virtualizer
import android.os.Build
import android.util.Log

class GlobalDspHelper {
    companion object {
        val instance: GlobalDspHelper by lazy { GlobalDspHelper() }
    }

    private var dp: DynamicsProcessing? = null
    private var eq: Equalizer? = null
    private var bassBoost: BassBoost? = null
    private var virtualizer: Virtualizer? = null
    private var loudness: LoudnessEnhancer? = null
    private var reverb: PresetReverb? = null

    private val isoFreqs = floatArrayOf(
        31.25f, 62.5f, 125f, 250f, 500f, 1000f, 2000f, 4000f, 8000f, 16000f
    )

    fun applyGlobal(
        enabled: Boolean,
        bandsDb: List<Double>,
        bassStrength: Int,
        virtualizerStrength: Int,
        loudnessMb: Int,
        reverbPreset: Int = 0
    ) {
        if (!enabled) {
            release()
            return
        }

        var usedDp = false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            try {
                if (dp == null) {
                    val cfg = DynamicsProcessing.Config.Builder(
                        DynamicsProcessing.VARIANT_FAVOR_FREQUENCY_RESOLUTION,
                        1,
                        true,
                        10,
                        false,
                        0,
                        false,
                        0,
                        true
                    ).build()
                    dp = DynamicsProcessing(100, 0, cfg).apply { this.enabled = true }
                    Log.i("Melopii_Nholm", "Global DynamicsProcessing attached on session 0")
                }
                dp?.let { proc ->
                    proc.enabled = true
                    proc.setInputGainAllChannelsTo((loudnessMb / 250.0f).coerceIn(0f, 6.0f))
                    val eqStage = DynamicsProcessing.Eq(true, true, 10)
                    for (i in 0 until 10) {
                        val db = bandsDb.getOrElse(i) { 0.0 }.toFloat().coerceIn(-15f, 15f)
                        val bassExtra = if (i <= 1) (bassStrength / 1000f) * 4.5f else 0f
                        eqStage.setBand(i, DynamicsProcessing.EqBand(true, isoFreqs[i], (db + bassExtra).coerceIn(-15f, 15f)))
                    }
                    proc.setPreEqAllChannelsTo(eqStage)
                    val postGain = (loudnessMb / 100.0f).coerceIn(0f, 10f)
                    val lim = DynamicsProcessing.Limiter(true, true, 0, 2.0f, 60.0f, 4.0f, -1.5f, postGain)
                    proc.setLimiterAllChannelsTo(lim)
                    usedDp = true
                }
            } catch (e: Exception) {
                Log.w("Melopii_Nholm", "DynamicsProcessing fallback to legacy Equalizer: ${e.message}")
                try { dp?.release() } catch (_: Exception) {}
                dp = null
            }
        }

        if (!usedDp) {
            try {
                if (eq == null) eq = Equalizer(100, 0)
                eq?.apply {
                    this.enabled = true
                    val numBands = numberOfBands.toInt()
                    val range = bandLevelRange
                    val minMb = range[0].toInt()
                    val maxMb = range[1].toInt()
                    for (b in 0 until numBands) {
                        val idx = ((b.toFloat() / numBands.coerceAtLeast(1)) * bandsDb.size).toInt().coerceIn(0, bandsDb.size - 1)
                        val targetMb = (bandsDb[idx] * 100.0).toInt().coerceIn(minMb, maxMb)
                        setBandLevel(b.toShort(), targetMb.toShort())
                    }
                }
            } catch (_: Exception) {}

            try {
                if (bassBoost == null) bassBoost = BassBoost(100, 0)
                bassBoost?.apply {
                    this.enabled = bassStrength > 0
                    if (strengthSupported) setStrength(bassStrength.coerceIn(0, 1000).toShort())
                }
            } catch (_: Exception) {}

            try {
                if (loudness == null) loudness = LoudnessEnhancer(0)
                loudness?.apply {
                    this.enabled = loudnessMb > 0
                    setTargetGain(loudnessMb.coerceIn(0, 1200))
                }
            } catch (_: Exception) {}
        }

        try {
            if (virtualizer == null) virtualizer = Virtualizer(100, 0)
            virtualizer?.apply {
                this.enabled = virtualizerStrength > 0
                if (strengthSupported) setStrength(virtualizerStrength.coerceIn(0, 1000).toShort())
            }
        } catch (_: Exception) {}

        try {
            if (reverbPreset > 0) {
                if (reverb == null) reverb = PresetReverb(100, 0)
                reverb?.apply {
                    this.enabled = true
                    preset = reverbPreset.coerceIn(0, 6).toShort()
                }
            } else {
                reverb?.enabled = false
            }
        } catch (_: Exception) {}
    }

    fun detectAudioContext(context: Context): Map<String, Any> {
        val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            ?: return mapOf(
                "outputType" to "device_speaker",
                "outputLabel" to "Device Speaker",
                "deviceId" to "out_device_speaker",
                "sourceType" to "music",
                "sourceLabel" to "Music"
            )

        var outputType = "device_speaker"
        var outputLabel = "Device Speaker"
        var deviceId = "out_device_speaker"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val inCall = am.mode == AudioManager.MODE_IN_CALL || am.mode == AudioManager.MODE_IN_COMMUNICATION
            @Suppress("DEPRECATION")
            val speakerOn = am.isSpeakerphoneOn
            val allDevices = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS).toList()
            val routedDevices = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                runCatching {
                    am.getAudioDevicesForAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_MEDIA)
                            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                            .build()
                    )
                }.getOrNull()?.takeIf { it.isNotEmpty() } ?: allDevices
            } else {
                allDevices
            }

            fun pickByPriority(list: List<AudioDeviceInfo>): AudioDeviceInfo? {
                return list.firstOrNull {
                    it.type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES ||
                        it.type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
                        it.type == AudioDeviceInfo.TYPE_USB_HEADSET ||
                        it.type == AudioDeviceInfo.TYPE_USB_DEVICE ||
                        it.type == AudioDeviceInfo.TYPE_LINE_ANALOG
                } ?: list.firstOrNull {
                    it.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP ||
                        it.type == AudioDeviceInfo.TYPE_BLE_HEADSET ||
                        it.type == AudioDeviceInfo.TYPE_BLE_SPEAKER ||
                        it.type == AudioDeviceInfo.TYPE_HEARING_AID
                } ?: if (inCall && !speakerOn) {
                    list.firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_EARPIECE }
                        ?: list.firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER }
                } else {
                    list.firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER }
                }
            }

            val preferred = pickByPriority(routedDevices) ?: pickByPriority(allDevices)

            if (preferred != null) {
                val pname = preferred.productName?.toString()?.trim().orEmpty()
                val lower = pname.lowercase()
                val slug = lower.replace(Regex("""[^a-z0-9]+"""), "_").trim('_')
                when (preferred.type) {
                    AudioDeviceInfo.TYPE_BLUETOOTH_A2DP,
                    AudioDeviceInfo.TYPE_BLE_HEADSET,
                    AudioDeviceInfo.TYPE_BLE_SPEAKER -> {
                        if (lower.contains("speaker") || lower.contains("boom") || lower.contains("soundbar")) {
                            outputType = "speaker"
                            outputLabel = pname.ifEmpty { "Bluetooth Speaker" }
                        } else if (lower.contains("headphone") || lower.contains("studio") || lower.contains("xm")) {
                            outputType = "headphones"
                            outputLabel = pname.ifEmpty { "BT Headphones" }
                        } else {
                            outputType = "airbuds"
                            outputLabel = pname.ifEmpty { "Airbuds / AirPods" }
                        }
                        deviceId = if (slug.isNotEmpty()) "bt_$slug" else "out_$outputType"
                    }
                    AudioDeviceInfo.TYPE_WIRED_HEADPHONES -> {
                        outputType = "headphones"
                        outputLabel = pname.ifEmpty { "Headphones" }
                        deviceId = "out_headphones"
                    }
                    AudioDeviceInfo.TYPE_WIRED_HEADSET,
                    AudioDeviceInfo.TYPE_USB_HEADSET -> {
                        outputType = "earphones"
                        outputLabel = pname.ifEmpty { "Earphones" }
                        deviceId = "out_earphones"
                    }
                    AudioDeviceInfo.TYPE_BUILTIN_EARPIECE -> {
                        outputType = "earpiece"
                        outputLabel = "Earpiece"
                        deviceId = "out_earpiece"
                    }
                    AudioDeviceInfo.TYPE_LINE_ANALOG,
                    AudioDeviceInfo.TYPE_HDMI -> {
                        outputType = "speaker"
                        outputLabel = pname.ifEmpty { "External Speaker" }
                        deviceId = "out_speaker"
                    }
                    else -> {
                        outputType = "device_speaker"
                        outputLabel = "Device Speaker"
                        deviceId = "out_device_speaker"
                    }
                }
            }
        }

        var sourceType = "music"
        var sourceLabel = "Music"
        if (am.mode == AudioManager.MODE_IN_CALL || am.mode == AudioManager.MODE_IN_COMMUNICATION) {
            sourceType = "calls"
            sourceLabel = "Voice Call"
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            try {
                val configs = am.activePlaybackConfigurations
                for (cfg in configs) {
                    val attr = cfg.audioAttributes
                    when {
                        attr.usage == AudioAttributes.USAGE_VOICE_COMMUNICATION -> {
                            sourceType = "calls"
                            sourceLabel = "Voice Call"
                        }
                        attr.usage == AudioAttributes.USAGE_GAME -> {
                            sourceType = "game"
                            sourceLabel = "Gaming"
                        }
                        attr.contentType == AudioAttributes.CONTENT_TYPE_MOVIE -> {
                            sourceType = "movie"
                            sourceLabel = "Movie / Video"
                        }
                        attr.contentType == AudioAttributes.CONTENT_TYPE_SPEECH -> {
                            sourceType = "podcast"
                            sourceLabel = "Podcast / Voice"
                        }
                        attr.usage == AudioAttributes.USAGE_MEDIA -> {
                            sourceType = "music"
                            sourceLabel = "Music"
                        }
                    }
                    if (sourceType != "music") break
                }
            } catch (_: Exception) {}
        }

        val activeAppPackage = detectForegroundPackage(context)
        return mapOf(
            "outputType" to outputType,
            "outputLabel" to outputLabel,
            "deviceId" to deviceId,
            "sourceType" to sourceType,
            "sourceLabel" to sourceLabel,
            "activeAppPackage" to activeAppPackage
        )
    }

    private fun detectForegroundPackage(context: Context): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1) {
            try {
                val usm = context.getSystemService(Context.USAGE_STATS_SERVICE) as? UsageStatsManager
                val now = System.currentTimeMillis()
                val stats = usm?.queryUsageStats(UsageStatsManager.INTERVAL_DAILY, now - 60_000L, now)
                val recent = stats?.maxByOrNull { it.lastTimeUsed }?.packageName
                if (!recent.isNullOrBlank() && recent != context.packageName) return recent
            } catch (_: Exception) {}
        }
        try {
            val am = context.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
            val procs = am?.runningAppProcesses
            val fg = procs?.firstOrNull {
                it.importance == ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND &&
                    it.pkgList.isNotEmpty() &&
                    it.pkgList[0] != context.packageName
            }?.pkgList?.firstOrNull()
            if (!fg.isNullOrBlank()) return fg
        } catch (_: Exception) {}
        return ""
    }

    fun release() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            try { dp?.release() } catch (_: Exception) {}
            dp = null
        }
        try { eq?.release() } catch (_: Exception) {}
        try { bassBoost?.release() } catch (_: Exception) {}
        try { virtualizer?.release() } catch (_: Exception) {}
        try { loudness?.release() } catch (_: Exception) {}
        try { reverb?.release() } catch (_: Exception) {}
        eq = null
        bassBoost = null
        virtualizer = null
        loudness = null
        reverb = null
    }
}
