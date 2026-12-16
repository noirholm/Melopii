package com.xpider.audiowebs.tile

import android.content.Context
import android.content.Intent
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import com.xpider.audiowebs.MainActivity

class AudioWebsTileService : TileService() {
    override fun onStartListening() {
        super.onStartListening()
        val prefs = getSharedPreferences("melopii_widget", Context.MODE_PRIVATE)
        val title = prefs.getString("title", null)
        val playing = prefs.getBoolean("playing", false)
        qsTile?.apply {
            state = if (playing) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
            label = "Melopii"
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                subtitle = if (!title.isNullOrBlank()) {
                    if (playing) "Playing • $title" else title
                } else {
                    "Tap to open"
                }
            }
            updateTile()
        }
    }

    override fun onClick() {
        super.onClick()
        val intent = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivityAndCollapse(intent)
    }
}
