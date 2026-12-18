package com.nholm.melopii.service

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import com.nholm.melopii.GlobalDspHelper
import com.nholm.melopii.MainActivity
import com.nholm.melopii.widget.BaseMelopiiWidgetProvider
import org.json.JSONArray

/**
 * Handles boot autostart (restoring Global EQ/FX + refreshing widgets in milliseconds)
 * and instant cold-wake when a widget/media button is pressed while the app is idle.
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        when (action) {
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_LOCKED_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED -> {
                val prefs = context.getSharedPreferences("melopii_widget", Context.MODE_PRIVATE)
                val fxEnabled = prefs.getBoolean("global_fx_enabled", false)
                if (fxEnabled) {
                    val bandsJson = prefs.getString("global_bands", null)
                    val bands = if (bandsJson != null) {
                        runCatching {
                            val arr = JSONArray(bandsJson)
                            List(arr.length()) { i -> arr.optDouble(i, 0.0) }
                        }.getOrElse { List(10) { 0.0 } }
                    } else {
                        List(10) { 0.0 }
                    }
                    GlobalDspHelper.instance.applyGlobal(
                        true,
                        bands,
                        prefs.getInt("global_bass", 0),
                        prefs.getInt("global_virt", 0),
                        prefs.getInt("global_loud", 0),
                        prefs.getInt("global_rev", 0)
                    )
                    Log.i("Melopii_Nholm", "Boot autostart restored Global EQ/FX")
                }
                runCatching { BaseMelopiiWidgetProvider.updateAll(context) }
            }
            "com.nholm.melopii.MEDIA_ACTION" -> {
                if (!MainActivity.isActive) {
                    val mediaAct = intent.getStringExtra("action") ?: "play_pause"
                    val wake = Intent(context, MainActivity::class.java).apply {
                        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                        putExtra("pending_media_action", mediaAct)
                    }
                    runCatching { context.startActivity(wake) }
                }
            }
        }
    }
}
