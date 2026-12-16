package com.xpider.audiowebs.widget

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
import com.xpider.audiowebs.MainActivity
import com.xpider.audiowebs.R

open class BaseMelopiiWidgetProvider(private val layoutRes: Int, private val hasPrev: Boolean, private val hasProgress: Boolean) : AppWidgetProvider() {

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(id, buildRemoteViews(context, layoutRes, hasPrev, hasProgress))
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
            accentArgb: Int = 0xFFC5C0FF.toInt()
        ) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putString("style", style)
                .putFloat("corner", cornerRadius.toFloat())
                .putFloat("opacity", opacity.toFloat())
                .putBoolean("showArt", showArt)
                .putBoolean("showProgress", showProgress)
                .putBoolean("showControls", showControls)
                .putInt("accent", accentArgb)
                .apply()
            updateAll(context)
        }

        fun updatePlaybackState(context: Context, title: String, artist: String, playing: Boolean, path: String?, progressPct: Int = 35) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putString("title", title)
                .putString("artist", artist)
                .putBoolean("playing", playing)
                .putString("path", path)
                .putInt("progress", progressPct.coerceIn(0, 100))
                .apply()
            updateAll(context)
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
                if (ids.isNotEmpty()) {
                    val views = buildRemoteViews(context, layout, flags.first, flags.second)
                    mgr.updateAppWidget(ids, views)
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
                    val c1 = Color.argb((alpha * 0.42f).toInt(), 255, 255, 255)
                    val c2 = Color.argb((alpha * 0.34f).toInt(), Color.red(accent), Color.green(accent), Color.blue(accent))
                    val c3 = Color.argb((alpha * 0.38f).toInt(), 140, 209, 230)
                    fill.shader = LinearGradient(0f, 0f, w.toFloat(), h.toFloat(), intArrayOf(c1, c2, c3), null, Shader.TileMode.CLAMP)
                    canvas.drawRoundRect(rect, rad, rad, fill)
                    val rim = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                        this.style = Paint.Style.STROKE
                        strokeWidth = 3f
                        color = Color.argb(145, 255, 255, 255)
                    }
                    canvas.drawRoundRect(rect, rad, rad, rim)
                }
                "material_you" -> {
                    val r = (Color.red(accent) * 0.32f + 20f).toInt().coerceIn(0, 255)
                    val g = (Color.green(accent) * 0.32f + 20f).toInt().coerceIn(0, 255)
                    val b = (Color.blue(accent) * 0.32f + 28f).toInt().coerceIn(0, 255)
                    val c1 = Color.argb((alpha * 0.92f).toInt(), r, g, b)
                    val c2 = Color.argb((alpha * 0.95f).toInt(), 18, 18, 28)
                    fill.shader = LinearGradient(0f, 0f, w.toFloat(), h.toFloat(), c1, c2, Shader.TileMode.CLAMP)
                    canvas.drawRoundRect(rect, rad, rad, fill)
                    val rim = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                        this.style = Paint.Style.STROKE
                        strokeWidth = 2f
                        color = Color.argb(90, Color.red(accent), Color.green(accent), Color.blue(accent))
                    }
                    canvas.drawRoundRect(rect, rad, rad, rim)
                }
                else -> {
                    fill.color = Color.argb((alpha * 0.84f).toInt(), 21, 21, 32)
                    canvas.drawRoundRect(rect, rad, rad, fill)
                    val rim = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                        this.style = Paint.Style.STROKE
                        strokeWidth = 2f
                        color = Color.argb(55, 255, 255, 255)
                    }
                    canvas.drawRoundRect(rect, rad, rad, rim)
                }
            }
            return bmp
        }

        private fun buildRemoteViews(context: Context, layoutRes: Int, hasPrev: Boolean, hasProgress: Boolean): RemoteViews {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val style = prefs.getString("style", "frost") ?: "frost"
            val corner = prefs.getFloat("corner", 26f)
            val opacity = prefs.getFloat("opacity", 0.85f)
            val accent = prefs.getInt("accent", 0xFFC5C0FF.toInt())
            val showArt = prefs.getBoolean("showArt", true)
            val showProgress = prefs.getBoolean("showProgress", true)
            val showControls = prefs.getBoolean("showControls", true)
            val title = prefs.getString("title", "Melopii") ?: "Melopii"
            val artist = prefs.getString("artist", "Tap to play music") ?: "Tap to play music"
            val playing = prefs.getBoolean("playing", false)
            val path = prefs.getString("path", null)
            val progress = prefs.getInt("progress", 0)

            val views = RemoteViews(context.packageName, layoutRes)
            views.setImageViewBitmap(R.id.widget_bg_img, renderDynamicBackground(style, corner, opacity, accent))
            views.setTextViewText(R.id.widget_title, title)
            views.setTextViewText(R.id.widget_artist, artist)
            views.setImageViewResource(R.id.widget_play_pause, if (playing) R.drawable.ic_widget_pause else R.drawable.ic_widget_play)

            views.setViewVisibility(R.id.widget_art, if (showArt) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.widget_controls, if (showControls) View.VISIBLE else View.GONE)
            if (hasProgress) {
                views.setViewVisibility(R.id.widget_progress, if (showProgress) View.VISIBLE else View.GONE)
                views.setProgressBar(R.id.widget_progress, 100, progress, false)
            }

            if (showArt) {
                val bmp = loadRoundedArt(path)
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
            return views
        }

        private fun mediaActionPending(context: Context, action: String, reqCode: Int): PendingIntent {
            val intent = Intent("com.xpider.audiowebs.MEDIA_ACTION").apply {
                setPackage(context.packageName)
                putExtra("action", action)
            }
            return PendingIntent.getBroadcast(context, reqCode, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }

        private fun loadRoundedArt(path: String?): Bitmap? {
            if (path.isNullOrBlank() || path.startsWith("online://")) return null
            val mmr = MediaMetadataRetriever()
            return try {
                mmr.setDataSource(path)
                val bytes = mmr.embeddedPicture ?: return null
                val raw = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: return null
                val size = 160
                val scaled = Bitmap.createScaledBitmap(raw, size, size, true)
                val out = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
                val canvas = Canvas(out)
                val paint = Paint(Paint.ANTI_ALIAS_FLAG)
                val rect = RectF(0f, 0f, size.toFloat(), size.toFloat())
                canvas.drawRoundRect(rect, 28f, 28f, paint)
                paint.xfermode = PorterDuffXfermode(PorterDuff.Mode.SRC_IN)
                canvas.drawBitmap(scaled, 0f, 0f, paint)
                out
            } catch (_: Exception) {
                null
            } finally {
                try { mmr.release() } catch (_: Exception) {}
            }
        }
    }
}

class MelopiiCompactWidgetProvider : BaseMelopiiWidgetProvider(R.layout.widget_compact_4x1, false, false)
class MelopiiClassicWidgetProvider : BaseMelopiiWidgetProvider(R.layout.widget_classic_4x2, true, true)
class MelopiiSquareWidgetProvider : BaseMelopiiWidgetProvider(R.layout.widget_square_2x2, true, false)
