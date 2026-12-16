package com.xpider.audiowebs

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.audiofx.BassBoost
import android.media.audiofx.Equalizer
import android.media.audiofx.LoudnessEnhancer
import android.media.audiofx.PresetReverb
import android.media.audiofx.Virtualizer
import android.os.Build

class GlobalDspHelper {
    private var eq: Equalizer? = null
    private var bassBoost: BassBoost? = null
    private var virtualizer: Virtualizer? = null
    private var loudness: LoudnessEnhancer? = null
    private var reverb: PresetReverb? = null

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
        try {
            if (eq == null) eq = Equalizer(0, 0)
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
            if (bassBoost == null) bassBoost = BassBoost(0, 0)
            bassBoost?.apply {
                this.enabled = bassStrength > 0
                if (strengthSupported) setStrength(bassStrength.coerceIn(0, 1000).toShort())
            }
        } catch (_: Exception) {}

        try {
            if (virtualizer == null) virtualizer = Virtualizer(0, 0)
            virtualizer?.apply {
                this.enabled = virtualizerStrength > 0
                if (strengthSupported) setStrength(virtualizerStrength.coerceIn(0, 1000).toShort())
            }
        } catch (_: Exception) {}

        try {
            if (loudness == null) loudness = LoudnessEnhancer(0)
            loudness?.apply {
                this.enabled = loudnessMb > 0
                setTargetGain(loudnessMb.coerceIn(0, 1200))
            }
        } catch (_: Exception) {}

        try {
            if (reverbPreset > 0) {
                if (reverb == null) reverb = PresetReverb(0, 0)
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
                "sourceType" to "music",
                "sourceLabel" to "Music"
            )

        var outputType = "device_speaker"
        var outputLabel = "Device Speaker"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val devices = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
            // Prioritize external/wireless devices over built-in speaker
            val preferred = devices.firstOrNull {
                it.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP ||
                    it.type == AudioDeviceInfo.TYPE_BLE_HEADSET ||
                    it.type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
                    it.type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES ||
                    it.type == AudioDeviceInfo.TYPE_USB_HEADSET ||
                    it.type == AudioDeviceInfo.TYPE_USB_DEVICE
            } ?: devices.firstOrNull {
                it.type == AudioDeviceInfo.TYPE_BUILTIN_EARPIECE
            } ?: devices.firstOrNull {
                it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER
            }

            if (preferred != null) {
                val pname = preferred.productName?.toString()?.trim().orEmpty()
                val lower = pname.lowercase()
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
                    }
                    AudioDeviceInfo.TYPE_WIRED_HEADPHONES -> {
                        outputType = "headphones"
                        outputLabel = pname.ifEmpty { "Headphones" }
                    }
                    AudioDeviceInfo.TYPE_WIRED_HEADSET,
                    AudioDeviceInfo.TYPE_USB_HEADSET -> {
                        outputType = "earphones"
                        outputLabel = pname.ifEmpty { "Earphones" }
                    }
                    AudioDeviceInfo.TYPE_BUILTIN_EARPIECE -> {
                        outputType = "earpiece"
                        outputLabel = "Earpiece"
                    }
                    AudioDeviceInfo.TYPE_LINE_ANALOG,
                    AudioDeviceInfo.TYPE_HDMI -> {
                        outputType = "speaker"
                        outputLabel = pname.ifEmpty { "External Speaker" }
                    }
                    else -> {
                        outputType = "device_speaker"
                        outputLabel = "Device Speaker"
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

        return mapOf(
            "outputType" to outputType,
            "outputLabel" to outputLabel,
            "sourceType" to sourceType,
            "sourceLabel" to sourceLabel
        )
    }

    fun release() {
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
