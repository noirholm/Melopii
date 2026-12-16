package com.xpider.audiowebs

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder

class AutoEqHelper(private val context: Context) {
    private val isoFreqs = intArrayOf(31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000)
    private var db: SQLiteDatabase? = null

    private fun ensureDb(): SQLiteDatabase? {
        db?.let { if (it.isOpen) return it }
        val dbFile = context.getDatabasePath("auto_eq.db")
        if (!dbFile.exists() || dbFile.length() < 1_000_000) {
            dbFile.parentFile?.mkdirs()
            context.assets.open("auto_eq.db").use { input ->
                FileOutputStream(dbFile).use { output ->
                    input.copyTo(output, 65536)
                }
            }
        }
        return if (dbFile.exists()) {
            SQLiteDatabase.openDatabase(dbFile.absolutePath, null, SQLiteDatabase.OPEN_READONLY).also {
                db = it
            }
        } else null
    }

    fun search(query: String, limit: Int = 40): List<Map<String, Any>> {
        val database = ensureDb() ?: return emptyList()
        val results = mutableListOf<Map<String, Any>>()
        val trimmed = query.trim()
        val sql = if (trimmed.isEmpty()) {
            "SELECT _id, name, meta FROM eq_presets WHERE parametric=0 LIMIT ?"
        } else {
            "SELECT _id, name, meta FROM eq_presets WHERE parametric=0 AND name LIKE ? LIMIT ?"
        }
        val args = if (trimmed.isEmpty()) arrayOf(limit.toString()) else arrayOf("%$trimmed%", limit.toString())
        database.rawQuery(sql, args).use { c ->
            while (c.moveToNext()) {
                results.add(
                    mapOf(
                        "id" to c.getInt(0),
                        "name" to (c.getString(1) ?: ""),
                        "meta" to (c.getString(2) ?: "")
                    )
                )
            }
        }
        return results
    }

    fun decodeBands(id: Int): List<Double>? {
        val database = ensureDb() ?: return null
        database.rawQuery("SELECT data_blob FROM eq_presets WHERE _id=?", arrayOf(id.toString())).use { c ->
            if (!c.moveToFirst()) return null
            val blob = c.getBlob(0) ?: return null
            return interpolate(blob)
        }
    }

    private fun interpolate(blob: ByteArray): List<Double>? {
        if (blob.size < 28) return null
        val bb = ByteBuffer.wrap(blob).order(ByteOrder.LITTLE_ENDIAN)
        val pairs = mutableListOf<Pair<Int, Float>>()
        var offset = 28
        while (offset + 8 <= blob.size) {
            val gain = bb.getFloat(offset)
            val freq = bb.getInt(offset + 4)
            if (freq > 0) pairs.add(freq to gain)
            offset += 12
        }
        if (pairs.isEmpty()) return null
        pairs.sortBy { it.first }

        return isoFreqs.map { iso ->
            val g = when {
                iso <= pairs.first().first -> pairs.first().second
                iso >= pairs.last().first -> pairs.last().second
                else -> {
                    var res = 0f
                    for (i in 0 until pairs.size - 1) {
                        val (f1, g1) = pairs[i]
                        val (f2, g2) = pairs[i + 1]
                        if (iso in f1..f2) {
                            val t = if (f2 == f1) 0f else (iso - f1).toFloat() / (f2 - f1).toFloat()
                            res = g1 + t * (g2 - g1)
                            break
                        }
                    }
                    res
                }
            }
            g.toDouble().coerceIn(-15.0, 15.0)
        }
    }
}
