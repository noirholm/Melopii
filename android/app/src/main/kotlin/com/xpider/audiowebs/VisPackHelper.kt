package com.xpider.audiowebs

import android.content.Context
import android.content.pm.PackageManager
import java.io.BufferedReader
import java.io.InputStreamReader

class VisPackHelper(private val context: Context) {

    fun listInstalledPresets(): List<Map<String, Any>> {
        val out = mutableListOf<Map<String, Any>>()
        val pm = context.packageManager
        val apps = try {
            pm.getInstalledApplications(PackageManager.GET_META_DATA)
        } catch (_: Exception) {
            return out
        }

        for (app in apps) {
            val meta = app.metaData ?: continue
            val hasVis = meta.getBoolean("com.maxmpz.PowerampVisPresets", false) ||
                app.packageName.endsWith(".vis")
            if (!hasVis) continue

            try {
                val pkgCtx = context.createPackageContext(app.packageName, 0)
                val files = pkgCtx.assets.list("milk_presets") ?: continue
                val appLabel = pm.getApplicationLabel(app).toString()
                for (f in files) {
                    if (f.endsWith(".milk", ignoreCase = true)) {
                        out.add(
                            mapOf(
                                "package" to app.packageName,
                                "packName" to appLabel,
                                "file" to f,
                                "name" to f.removeSuffix(".milk").trim()
                            )
                        )
                    }
                }
            } catch (_: Exception) {}
        }
        return out
    }

    fun parseMilkPreset(pkg: String, file: String): Map<String, Any>? {
        return try {
            val pkgCtx = context.createPackageContext(pkg, 0)
            val map = mutableMapOf<String, Any>(
                "name" to file.removeSuffix(".milk").trim(),
                "waveMode" to 0,
                "waveR" to 0.78,
                "waveG" to 0.75,
                "waveB" to 1.0,
                "waveAlpha" to 0.9,
                "waveScale" to 1.0,
                "decay" to 0.92,
                "rot" to 0.01,
                "zoom" to 1.01,
                "warp" to 0.25,
                "obR" to 0.4,
                "obG" to 0.6,
                "obB" to 0.95
            )
            pkgCtx.assets.open("milk_presets/$file").use { stream ->
                BufferedReader(InputStreamReader(stream)).useLines { lines ->
                    for (line in lines) {
                        val idx = line.indexOf('=')
                        if (idx <= 0) continue
                        val k = line.substring(0, idx).trim()
                        val v = line.substring(idx + 1).trim()
                        when (k) {
                            "nWaveMode" -> v.toIntOrNull()?.let { map["waveMode"] = it }
                            "wave_r" -> v.toDoubleOrNull()?.let { map["waveR"] = it.coerceIn(0.0, 1.0) }
                            "wave_g" -> v.toDoubleOrNull()?.let { map["waveG"] = it.coerceIn(0.0, 1.0) }
                            "wave_b" -> v.toDoubleOrNull()?.let { map["waveB"] = it.coerceIn(0.0, 1.0) }
                            "fWaveAlpha" -> v.toDoubleOrNull()?.let { map["waveAlpha"] = it.coerceIn(0.1, 1.0) }
                            "fWaveScale" -> v.toDoubleOrNull()?.let { map["waveScale"] = it.coerceIn(0.2, 2.5) }
                            "fDecay" -> v.toDoubleOrNull()?.let { map["decay"] = it.coerceIn(0.5, 0.99) }
                            "rot" -> v.toDoubleOrNull()?.let { map["rot"] = it.coerceIn(-0.15, 0.15) }
                            "zoom" -> v.toDoubleOrNull()?.let { map["zoom"] = it.coerceIn(0.9, 1.15) }
                            "warp" -> v.toDoubleOrNull()?.let { map["warp"] = it.coerceIn(0.0, 2.0) }
                            "ob_r" -> v.toDoubleOrNull()?.let { map["obR"] = it.coerceIn(0.0, 1.0) }
                            "ob_g" -> v.toDoubleOrNull()?.let { map["obG"] = it.coerceIn(0.0, 1.0) }
                            "ob_b" -> v.toDoubleOrNull()?.let { map["obB"] = it.coerceIn(0.0, 1.0) }
                        }
                    }
                }
            }
            map
        } catch (_: Exception) {
            null
        }
    }
}
