package com.nholm.melopii.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RectF
import android.graphics.Shader
import android.media.MediaMetadataRetriever
import android.view.View
import android.widget.RemoteViews
import com.nholm.melopii.MainActivity
import com.nholm.melopii.R

open class BaseMelopiiWidgetProvider(private val layoutRes: Int, private val hasPrev: Boolean, private val hasProgress: Boolean) : AppWidgetProvider() {

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(id, buildRemoteViews(context, id, layoutRes, hasPrev, hasProgress))
        }
    }

    companion object {
        private const val PREFS = "melopii_widget"

        fun saveConfigAndUpdate(
            context: Context,
            style: String,
            cornerRadius: Double,
            opacity: Double,
            showArt: Boolean,
            showProgress: Boolean,
            showControls: Boolean,
            accentArgb: Int = 0xFFC5C0FF.toInt(),
            artStyle: String = "rounded",
            titleSize: String = "medium",
            showArtist: Boolean = true,
            showPrevNext: Boolean = true
        ) {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val ed = prefs.edit()
            for (k in prefs.all.keys) {
                if (k.contains("_")) ed.remove(k)
            }
            ed.putString("style", style)
                .putFloat("corner", cornerRadius.toFloat())
                .putFloat("opacity", opacity.toFloat())
                .putBoolean("showArt", showArt)
                .putBoolean("showProgress", showProgress)
                .putBoolean("showControls", showControls)
                .putInt("accent", accentArgb)
                .putString("artStyle", artStyle)
                .putString("titleSize", titleSize)
                .putBoolean("showArtist", showArtist)
                .putBoolean("showPrevNext", showPrevNext)
                .apply()
            updateAll(context)
        }

        fun updatePlaybackState(context: Context, title: String, artist: String, playing: Boolean, path: String?, progressPct: Int = 35, artUrl: String? = null) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putString("title", title)
                .putString("artist", artist)
                .putBoolean("playing", playing)
                .putString("path", path)
                .putString("artUrl", artUrl)
                .putInt("progress", progressPct.coerceIn(0, 100))
                .apply()
            updateAll(context)
        }

        fun updateWidgetById(context: Context, appWidgetId: Int) {
            val mgr = AppWidgetManager.getInstance(context)
            val info = mgr.getAppWidgetInfo(appWidgetId) ?: return
            val clsName = info.provider.className
            val (layout, hasPrev, hasProgress) = when {
                clsName.endsWith("MelopiiCompactWidgetProvider") -> Triple(R.layout.widget_compact_4x1, false, false)
                clsName.endsWith("MelopiiSquareWidgetProvider") -> Triple(R.layout.widget_square_2x2, true, false)
                else -> Triple(R.layout.widget_classic_4x2, true, true)
            }
            mgr.updateAppWidget(appWidgetId, buildRemoteViews(context, appWidgetId, layout, hasPrev, hasProgress))
        }

        fun updateAll(context: Context) {
            val mgr = AppWidgetManager.getInstance(context)
            val providers = listOf(
                Triple(MelopiiCompactWidgetProvider::class.java, R.layout.widget_compact_4x1, false to false),
                Triple(MelopiiClassicWidgetProvider::class.java, R.layout.widget_classic_4x2, true to true),
                Triple(MelopiiSquareWidgetProvider::class.java, R.layout.widget_square_2x2, true to false)
            )
            for ((cls, layout, flags) in providers) {
                val ids = mgr.getAppWidgetIds(ComponentName(context, cls))
                for (id in ids) {
                    val views = buildRemoteViews(context, id, layout, flags.first, flags.second)
                    mgr.updateAppWidget(id, views)
                }
            }
        }

        private fun renderDynamicBackground(style: String, cornerDp: Float, opacity: Float, accent: Int): Bitmap {
            val w = 480
            val h = 240
            val rad = (cornerDp * 1.5f).coerceIn(12f, 64f)
            val alpha = (opacity.coerceIn(0.3f, 1.0f) * 255).toInt()
            val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bmp)
            val rect = RectF(2f, 2f, w - 2f, h - 2f)
            val fill = Paint(Paint.ANTI_ALIAS_FLAG)

            when (style) {
                "liquid" -> {
                    // HyperOS-style Liquid Glass: translucent specular sweep + directional rim refraction
                    val c1 = Color.argb((alpha * 0.48f).toInt(), 255, 255, 255)
                    val c2 = Color.argb((alpha * 0.36f).toInt(), Color.red(accent), Color.green(accent), Color.blue(accent))
                    val c3 = Color.argb((alpha * 0.30f).toInt(), 140, 209, 230)
                    val c4 = Color.argb((alpha * 0.22f).toInt(), 255, 255, 255)
                    fill.shader = LinearGradient(0f, 0f, w.toFloat(), h.toFloat(), intArrayOf(c1, c2, c3, c4), null, Shader.TileMode.CLAMP)
                    canvas.drawRoundRect(rect, rad, rad, fill)
                    val specRim = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                        this.style = Paint.Style.STROKE
                        strokeWidth = 3.2f
                        shader = LinearGradient(
                            0f, 0f, w.toFloat(), h.toFloat(),
                            intArrayOf(Color.argb(210, 255, 255, 255), Color.argb(95, Color.red(accent), Color.green(accent), Color.blue(accent)), Color.argb(165, 255, 255, 255)),
                            null, Shader.TileMode.CLAMP
                        )
                    }
                    canvas.drawRoundRect(rect, rad, rad, specRim)
                }
                "material_you" -> {
                    val r = (Color.red(accent) * 0.38f + 22f).toInt().coerceIn(0, 255)
                    val g = (Color.green(accent) * 0.38f + 22f).toInt().coerceIn(0, 255)
                    val b = (Color.blue(accent) * 0.38f + 30f).toInt().coerceIn(0, 255)
                    val c1 = Color.argb((alpha * 0.94f).toInt(), r, g, b)
                    val c2 = Color.argb((alpha * 0.96f).toInt(), 18, 18, 28)
                    fill.shader = LinearGradient(0f, 0f, w.toFloat(), h.toFloat(), c1, c2, Shader.TileMode.CLAMP)
                    canvas.drawRoundRect(rect, rad, rad, fill)
                    val rim = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                        this.style = Paint.Style.STROKE
                        strokeWidth = 2.2f
                        color = Color.argb(115, Color.red(accent), Color.green(accent), Color.blue(accent))
                    }
                    canvas.drawRoundRect(rect, rad, rad, rim)
                }
                else -> {
                    fill.shader = LinearGradient(
                        0f, 0f, 0f, h.toFloat(),
                        Color.argb((alpha * 0.86f).toInt(), 30, 30, 46),
                        Color.argb((alpha * 0.92f).toInt(), 18, 18, 28),
                        Shader.TileMode.CLAMP
                    )
                    canvas.drawRoundRect(rect, rad, rad, fill)
                    val rim = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                        this.style = Paint.Style.STROKE
                        strokeWidth = 2.2f
                        color = Color.argb(72, 255, 255, 255)
                    }
                    canvas.drawRoundRect(rect, rad, rad, rim)
                }
            }
            return bmp
        }

        private fun buildRemoteViews(context: Context, appWidgetId: Int, layoutRes: Int, hasPrev: Boolean, hasProgress: Boolean): RemoteViews {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val style = prefs.getString("style_$appWidgetId", prefs.getString("style", "frost")) ?: "frost"
            val corner = prefs.getFloat("corner_$appWidgetId", prefs.getFloat("corner", 28f))
            val opacity = prefs.getFloat("opacity_$appWidgetId", prefs.getFloat("opacity", 0.85f))
            val accent = prefs.getInt("accent_$appWidgetId", prefs.getInt("accent", 0xFFC5C0FF.toInt()))
            val showArt = prefs.getBoolean("showArt_$appWidgetId", prefs.getBoolean("showArt", true))
            val showProgress = prefs.getBoolean("showProgress_$appWidgetId", prefs.getBoolean("showProgress", true))
            val showControls = prefs.getBoolean("showControls_$appWidgetId", prefs.getBoolean("showControls", true))
            val artStyle = prefs.getString("artStyle_$appWidgetId", prefs.getString("artStyle", "rounded")) ?: "rounded"
            val titleSize = prefs.getString("titleSize_$appWidgetId", prefs.getString("titleSize", "medium")) ?: "medium"
            val showArtist = prefs.getBoolean("showArtist_$appWidgetId", prefs.getBoolean("showArtist", true))
            val showPrevNext = prefs.getBoolean("showPrevNext_$appWidgetId", prefs.getBoolean("showPrevNext", true))
            val title = prefs.getString("title", "Melopii") ?: "Melopii"
            val artist = prefs.getString("artist", "Tap to play music") ?: "Tap to play music"
            val playing = prefs.getBoolean("playing", false)
            val path = prefs.getString("path", null)
            val artUrl = prefs.getString("artUrl", null)
            val progress = prefs.getInt("progress", 0)

            val views = RemoteViews(context.packageName, layoutRes)
            views.setImageViewBitmap(R.id.widget_bg_img, renderDynamicBackground(style, corner, opacity, accent))
            views.setTextViewText(R.id.widget_title, title)
            views.setTextViewTextSize(
                R.id.widget_title,
                android.util.TypedValue.COMPLEX_UNIT_SP,
                when (titleSize) { "small" -> 13.5f; "large" -> 18f; else -> 16f }
            )
            views.setTextViewText(R.id.widget_artist, artist)
            views.setViewVisibility(R.id.widget_artist, if (showArtist) View.VISIBLE else View.GONE)
            views.setImageViewResource(R.id.widget_play_pause, if (playing) R.drawable.ic_widget_pause else R.drawable.ic_widget_play)

            views.setViewVisibility(R.id.widget_art, if (showArt) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.widget_controls, if (showControls) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.widget_next, if (showPrevNext) View.VISIBLE else View.GONE)
            if (hasPrev) {
                views.setViewVisibility(R.id.widget_prev, if (showPrevNext) View.VISIBLE else View.GONE)
            }
            if (hasProgress) {
                views.setViewVisibility(R.id.widget_progress, if (showProgress) View.VISIBLE else View.GONE)
                views.setProgressBar(R.id.widget_progress, 100, progress, false)
            }

            if (showArt) {
                val bmp = loadRoundedArt(context, path, artUrl, artStyle)
                if (bmp != null) {
                    views.setImageViewBitmap(R.id.widget_art, bmp)
                } else {
                    views.setImageViewResource(R.id.widget_art, R.mipmap.ic_launcher_round)
                }
            }

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            }
            val openPending = PendingIntent.getActivity(context, 100, launchIntent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            views.setOnClickPendingIntent(R.id.widget_root, openPending)

            views.setOnClickPendingIntent(R.id.widget_play_pause, mediaActionPending(context, "toggle", 101))
            views.setOnClickPendingIntent(R.id.widget_next, mediaActionPending(context, "next", 102))
            if (hasPrev) {
                views.setOnClickPendingIntent(R.id.widget_prev, mediaActionPending(context, "prev", 103))
            }
            val cfgIntent = Intent(context, MainActivity::class.java).apply {
                putExtra("open_widget_studio", true)
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            }
            val cfgPending = PendingIntent.getActivity(
                context,
                200 + appWidgetId,
                cfgIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_config, cfgPending)
            return views
        }

        private fun mediaActionPending(context: Context, action: String, reqCode: Int): PendingIntent {
            val intent = Intent("com.nholm.melopii.MEDIA_ACTION").apply {
                setPackage(context.packageName)
                putExtra("action", action)
            }
            return PendingIntent.getBroadcast(context, reqCode, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }

        private fun loadRoundedArt(context: Context, path: String?, artUrl: String?, artStyle: String = "rounded"): Bitmap? {
            var raw: Bitmap? = null
            if (!path.isNullOrBlank()) {
                val customFile = java.io.File(java.io.File(context.filesDir, "custom_covers"), "${path.hashCode()}.jpg")
                if (customFile.exists()) {
                    raw = runCatching { BitmapFactory.decodeFile(customFile.absolutePath) }.getOrNull()
                }
            }
            if (raw == null && !artUrl.isNullOrBlank()) {
                val cacheFile = java.io.File(java.io.File(context.filesDir, "online_art_cache"), "${artUrl.hashCode()}.jpg")
                if (cacheFile.exists()) {
                    raw = runCatching { BitmapFactory.decodeFile(cacheFile.absolutePath) }.getOrNull()
                } else if (artUrl.startsWith("http")) {
                    Thread {
                        runCatching {
                            val dir = java.io.File(context.filesDir, "online_art_cache").apply { if (!exists()) mkdirs() }
                            val f = java.io.File(dir, "${artUrl.hashCode()}.jpg")
                            val conn = (java.net.URL(artUrl).openConnection() as java.net.HttpURLConnection).apply {
                                connectTimeout = 5000
                                readTimeout = 6000
                            }
                            if (conn.responseCode == 200) {
                                val bytes = conn.inputStream.use { it.readBytes() }
                                if (bytes.isNotEmpty()) {
                                    f.writeBytes(bytes)
                                    updateAll(context)
                                }
                            }
                            conn.disconnect()
                        }
                    }.start()
                }
            }
            if (raw == null && !path.isNullOrBlank() && !path.startsWith("online://") && !path.startsWith("http")) {
                val mmr = MediaMetadataRetriever()
                raw = try {
                    mmr.setDataSource(path)
                    val bytes = mmr.embeddedPicture
                    if (bytes != null) BitmapFactory.decodeByteArray(bytes, 0, bytes.size) else null
                } catch (_: Exception) {
                    null
                } finally {
                    try { mmr.release() } catch (_: Exception) {}
                }
            }
            if (raw == null) return null
            val size = 160
            val scaled = Bitmap.createScaledBitmap(raw, size, size, true)
            val out = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(out)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG)
            val rect = RectF(0f, 0f, size.toFloat(), size.toFloat())
            val rad = when (artStyle) {
                "disc", "circle" -> size / 2f
                "square" -> 10f
                else -> 28f
            }
            canvas.drawRoundRect(rect, rad, rad, paint)
            paint.xfermode = PorterDuffXfermode(PorterDuff.Mode.SRC_IN)
            canvas.drawBitmap(scaled, 0f, 0f, paint)
            if (artStyle == "disc") {
                val hole = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#141420") }
                canvas.drawCircle(size / 2f, size / 2f, size * 0.12f, hole)
            }
            return out
        }
    }
}

class MelopiiCompactWidgetProvider : BaseMelopiiWidgetProvider(R.layout.widget_compact_4x1, false, false)
class MelopiiClassicWidgetProvider : BaseMelopiiWidgetProvider(R.layout.widget_classic_4x2, true, true)
class MelopiiSquareWidgetProvider : BaseMelopiiWidgetProvider(R.layout.widget_square_2x2, true, false)
