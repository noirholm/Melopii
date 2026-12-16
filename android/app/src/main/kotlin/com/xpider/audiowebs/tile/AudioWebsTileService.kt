package com.xpider.audiowebs.tile

import android.content.Context
import android.content.Intent
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import com.xpider.audiowebs.GlobalDspHelper
import com.xpider.audiowebs.MainActivity
import org.json.JSONArray

class AudioWebsTileService : TileService() {

    private fun refreshTile() {
        val prefs = getSharedPreferences("melopii_widget", Context.MODE_PRIVATE)
        val enabled = prefs.getBoolean("global_fx_enabled", false)
        val title = prefs.getString("title", null)
        qsTile?.apply {
            state = if (enabled) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
            label = "Melopii FX"
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                subtitle = if (enabled) {
                    if (!title.isNullOrBlank()) "Active • $title" else "Global EQ Active"
                } else {
                    "Off"
                }
            }
            updateTile()
        }
    }

    override fun onStartListening() {
        super.onStartListening()
        refreshTile()
    }

    override fun onClick() {
        super.onClick()
        val prefs = getSharedPreferences("melopii_widget", Context.MODE_PRIVATE)
        val next = !prefs.getBoolean("global_fx_enabled", false)
        prefs.edit().putBoolean("global_fx_enabled", next).apply()

        val bandsJson = prefs.getString("global_bands", null)
        val bands = if (bandsJson != null) {
            runCatching {
                val arr = JSONArray(bandsJson)
                List(arr.length()) { i -> arr.optDouble(i, 0.0) }
            }.getOrElse { List(10) { 0.0 } }
        } else {
            List(10) { 0.0 }
        }
        val bass = prefs.getInt("global_bass", 0)
        val virt = prefs.getInt("global_virt", 0)
        val loud = prefs.getInt("global_loud", 0)
        val rev = prefs.getInt("global_rev", 0)

        GlobalDspHelper.instance.applyGlobal(next, bands, bass, virt, loud, rev)
        sendBroadcast(Intent("com.xpider.audiowebs.GLOBAL_FX_TOGGLED").apply {
            setPackage(packageName)
            putExtra("enabled", next)
        })
        refreshTile()
    }
}
