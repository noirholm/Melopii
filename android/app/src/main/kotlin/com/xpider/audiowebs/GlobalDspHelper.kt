package com.xpider.audiowebs

import android.media.audiofx.BassBoost
import android.media.audiofx.Equalizer
import android.media.audiofx.LoudnessEnhancer
import android.media.audiofx.Virtualizer

class GlobalDspHelper {
    private var eq: Equalizer? = null
    private var bassBoost: BassBoost? = null
    private var virtualizer: Virtualizer? = null
    private var loudness: LoudnessEnhancer? = null

    fun applyGlobal(
        enabled: Boolean,
        bandsDb: List<Double>,
        bassStrength: Int,
        virtualizerStrength: Int,
        loudnessMb: Int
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
                setTargetGain(loudnessMb.coerceIn(0, 1000))
            }
        } catch (_: Exception) {}
    }

    fun release() {
        try { eq?.release() } catch (_: Exception) {}
        try { bassBoost?.release() } catch (_: Exception) {}
        try { virtualizer?.release() } catch (_: Exception) {}
        try { loudness?.release() } catch (_: Exception) {}
        eq = null
        bassBoost = null
        virtualizer = null
        loudness = null
    }
}
