package com.nholm.melopii

import android.content.Context
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.media.MediaScannerConnection
import android.os.Environment
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Callable
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

class OnlineMusicHelper(private val context: Context) {

    private data class ClientProfile(
        val name: String,
        val version: String,
        val userAgent: String,
        val origin: String? = null
    )

    private val webRemix = ClientProfile(
        name = "WEB_REMIX",
        version = "1.20260707.12.00",
        userAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/141.0.0.0 Safari/537.36",
        origin = "https://music.youtube.com"
    )

    private val playerClients = listOf(
        ClientProfile(
            name = "ANDROID_VR",
            version = "1.65.10",
            userAgent = "com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip"
        ),
        ClientProfile(
            name = "IOS",
            version = "21.26.4",
            userAgent = "com.google.ios.youtube/21.26.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)"
        ),
        ClientProfile(
            name = "ANDROID_MUSIC",
            version = "8.39.42",
            userAgent = "com.google.android.apps.youtube.music/8.39.42 (Linux; U; Android 15; en_US; Pixel 9 Pro; Build/AP4A.250205.002) gzip"
        )
    )

    private val cacheDir: File
        get() = File(context.cacheDir, "online_cache").apply { if (!exists()) mkdirs() }

    private val artCache = HashMap<String, ByteArray>()
    private val saavnUrlMap = java.util.concurrent.ConcurrentHashMap<String, String>()

    private fun decodeHtml(s: String): String {
        return s.replace("&amp;", "&")
            .replace("&quot;", "\"")
            .replace("&#039;", "'")
            .replace("&lt;", "<")
            .replace("&gt;", ">")
    }

    fun searchOnline(query: String, limit: Int = 25): List<Map<String, Any>> {
        if (query.isBlank()) return emptyList()
        val saavnHits = searchSaavn(query, limit)
        if (saavnHits.size >= 8) return saavnHits.take(limit)
        val audiusHits = searchAudius(query, (limit - saavnHits.size).coerceAtLeast(6))
        return (saavnHits + audiusHits).take(limit)
    }

    fun searchSaavn(query: String, limit: Int = 20): List<Map<String, Any>> {
        val enc = java.net.URLEncoder.encode(query.trim(), "UTF-8")
        val json = httpGet(
            "https://jiosaavn-api-privatecvc2.vercel.app/search/songs?query=$enc&limit=$limit",
            mapOf("User-Agent" to webRemix.userAgent)
        ) ?: return emptyList()
        val root = runCatching { JSONObject(json) }.getOrNull() ?: return emptyList()
        val results = root.optJSONObject("data")?.optJSONArray("results") ?: return emptyList()
        val out = mutableListOf<Map<String, Any>>()
        for (i in 0 until results.length().coerceAtMost(limit)) {
            val t = results.optJSONObject(i) ?: continue
            val id = t.optString("id").takeIf { it.isNotBlank() } ?: continue
            val title = decodeHtml(t.optString("name")).takeIf { it.isNotBlank() } ?: continue
            val artist = decodeHtml(t.optString("primaryArtists")).ifBlank { "Melopii Stream" }
            val album = decodeHtml(t.optJSONObject("album")?.optString("name").orEmpty()).ifBlank { "Mainstream Hits" }
            val durMs = t.optLong("duration", 0L) * 1000L
            val imgs = t.optJSONArray("image")
            val artUrl = if (imgs != null && imgs.length() > 0) {
                imgs.optJSONObject(imgs.length() - 1)?.optString("link").orEmpty()
            } else ""
            val dls = t.optJSONArray("downloadUrl")
            val dlUrl = if (dls != null && dls.length() > 0) {
                dls.optJSONObject(dls.length() - 1)?.optString("link").orEmpty()
            } else ""
            if (dlUrl.isNotBlank()) saavnUrlMap[id] = dlUrl
            out.add(mapOf(
                "id" to id.hashCode(),
                "videoId" to "saavn://$id",
                "path" to "saavn://$id",
                "title" to title,
                "artist" to artist,
                "album" to album,
                "durationMs" to durMs,
                "folder" to "Online Streams",
                "artUrl" to artUrl,
                "isOnline" to true
            ))
        }
        return out
    }

    fun searchAudius(query: String, limit: Int = 15): List<Map<String, Any>> {
        val enc = java.net.URLEncoder.encode(query.trim(), "UTF-8")
        val json = httpGet("https://discoveryprovider.audius.co/v1/tracks/search?query=$enc&app_name=Melopii&limit=$limit", mapOf("User-Agent" to webRemix.userAgent))
            ?: return emptyList()
        return parseAudiusTracks(json, limit)
    }

    fun getAudiusTrending(genre: String? = null, limit: Int = 10): List<Map<String, Any>> {
        val gParam = if (!genre.isNullOrBlank()) "&genre=${java.net.URLEncoder.encode(genre, "UTF-8")}" else ""
        val json = httpGet("https://discoveryprovider.audius.co/v1/tracks/trending?app_name=Melopii&limit=$limit$gParam", mapOf("User-Agent" to webRemix.userAgent))
            ?: return emptyList()
        return parseAudiusTracks(json, limit)
    }

    private fun parseAudiusTracks(jsonStr: String, limit: Int): List<Map<String, Any>> {
        val root = runCatching { JSONObject(jsonStr) }.getOrNull() ?: return emptyList()
        val data = root.optJSONArray("data") ?: return emptyList()
        val out = mutableListOf<Map<String, Any>>()
        for (i in 0 until data.length().coerceAtMost(limit)) {
            val t = data.optJSONObject(i) ?: continue
            val id = t.optString("id").takeIf { it.isNotBlank() } ?: continue
            val title = t.optString("title").takeIf { it.isNotBlank() } ?: continue
            val artist = t.optJSONObject("user")?.optString("name")?.takeIf { it.isNotBlank() } ?: "Audius Artist"
            val genre = t.optString("genre").ifBlank { "Online Stream" }
            val durMs = t.optLong("duration", 0L) * 1000L
            val artObj = t.optJSONObject("artwork")
            val artUrl = artObj?.optString("480x480")?.takeIf { it.isNotBlank() }
                ?: artObj?.optString("150x150").orEmpty()
            out.add(mapOf(
                "id" to id.hashCode(),
                "videoId" to "audius://$id",
                "path" to "audius://$id",
                "title" to title,
                "artist" to artist,
                "album" to genre,
                "durationMs" to durMs,
                "folder" to "Online Streams",
                "artUrl" to artUrl,
                "isOnline" to true
            ))
        }
        return out
    }

    fun getHomeFeed(): List<Map<String, Any>> {
        val sections = listOf(
            "Global Mainstream Hits" to {
                (searchSaavn("The Weeknd", 6) + searchSaavn("Taylor Swift", 6)).distinctBy { it["path"] }
            },
            "Trending Pop & R&B" to { searchSaavn("Sabrina Carpenter", 10) },
            "Desi & Bollywood Hits" to { searchSaavn("Arijit Singh", 10) },
            "Electronic & Indie" to { getAudiusTrending("Electronic", 10) }
        )
        val pool = Executors.newFixedThreadPool(4)
        val futures = sections.map { (title, loader) ->
            pool.submit(Callable<Map<String, Any>> {
                val tracks = loader()
                mapOf("title" to title, "tracks" to tracks)
            })
        }
        val out = futures.mapNotNull { runCatching { it.get() }.getOrNull() }
            .filter { (it["tracks"] as? List<*>)?.isNotEmpty() == true }
        pool.shutdown()
        return out
    }

    private fun collectRenderers(node: Any?, out: MutableList<Map<String, Any>>, limit: Int) {
        if (out.size >= limit || node == null) return
        when (node) {
            is JSONObject -> {
                if (node.has("musicResponsiveListItemRenderer")) {
                    parseMusicItem(node.getJSONObject("musicResponsiveListItemRenderer"))?.let { out.add(it) }
                    if (out.size >= limit) return
                }
                val keys = node.keys()
                while (keys.hasNext()) {
                    collectRenderers(node.opt(keys.next()), out, limit)
                    if (out.size >= limit) return
                }
            }
            is JSONArray -> {
                for (i in 0 until node.length()) {
                    collectRenderers(node.opt(i), out, limit)
                    if (out.size >= limit) return
                }
            }
        }
    }

    private fun parseMusicItem(r: JSONObject): Map<String, Any>? {
        val videoId = r.optJSONObject("playlistItemData")?.optString("videoId")?.takeIf { it.isNotBlank() }
            ?: r.optJSONObject("overlay")
                ?.optJSONObject("musicItemThumbnailOverlayRenderer")
                ?.optJSONObject("content")
                ?.optJSONObject("musicPlayButtonRenderer")
                ?.optJSONObject("playNavigationEndpoint")
                ?.optJSONObject("watchEndpoint")
                ?.optString("videoId")?.takeIf { it.isNotBlank() }
            ?: return null

        val cols = r.optJSONArray("flexColumns") ?: return null
        val title = extractRunsText(
            cols.optJSONObject(0)
                ?.optJSONObject("musicResponsiveListItemFlexColumnRenderer")
                ?.optJSONObject("text")
        ).ifBlank { return null }

        val subRuns = cols.optJSONObject(1)
            ?.optJSONObject("musicResponsiveListItemFlexColumnRenderer")
            ?.optJSONObject("text")
            ?.optJSONArray("runs")

        var artist = "Unknown Artist"
        var album = "Online Stream"
        var durationMs = 0L

        if (subRuns != null) {
            val parts = mutableListOf<String>()
            for (i in 0 until subRuns.length()) {
                val txt = subRuns.optJSONObject(i)?.optString("text")?.trim().orEmpty()
                if (txt.isNotEmpty() && txt != "•" && txt != "·") {
                    parts.add(txt)
                }
            }
            if (parts.isNotEmpty()) artist = parts[0]
            if (parts.size >= 2 && !parts[1].contains(":")) album = parts[1]
            val durStr = parts.lastOrNull { it.matches(Regex("""\d+:\d{2}(:\d{2})?""")) }
            if (durStr != null) durationMs = parseDurationMs(durStr)
        }

        val thumbs = r.optJSONObject("thumbnail")
            ?.optJSONObject("musicThumbnailRenderer")
            ?.optJSONObject("thumbnail")
            ?.optJSONArray("thumbnails")
        var artUrl = ""
        if (thumbs != null && thumbs.length() > 0) {
            artUrl = thumbs.optJSONObject(thumbs.length() - 1)?.optString("url").orEmpty()
        }

        return mapOf(
            "id" to videoId.hashCode(),
            "videoId" to videoId,
            "path" to "online://$videoId",
            "title" to title,
            "artist" to artist,
            "album" to album,
            "durationMs" to durationMs,
            "folder" to "Online Streams",
            "artUrl" to artUrl,
            "isOnline" to true
        )
    }

    private fun extractRunsText(textObj: JSONObject?): String {
        val runs = textObj?.optJSONArray("runs") ?: return ""
        val sb = StringBuilder()
        for (i in 0 until runs.length()) {
            sb.append(runs.optJSONObject(i)?.optString("text").orEmpty())
        }
        return sb.toString().trim()
    }

    private fun parseDurationMs(s: String): Long {
        val p = s.split(":").mapNotNull { it.toLongOrNull() }
        return when (p.size) {
            2 -> (p[0] * 60 + p[1]) * 1000L
            3 -> (p[0] * 3600 + p[1] * 60 + p[2]) * 1000L
            else -> 0L
        }
    }

    private fun searchOnlineInternal(query: String, limit: Int, params: String?): List<Map<String, Any>> {
        val body = JSONObject().apply {
            put("context", JSONObject().apply {
                put("client", JSONObject().apply {
                    put("clientName", webRemix.name)
                    put("clientVersion", webRemix.version)
                    put("hl", "en")
                    put("gl", "US")
                })
            })
            put("query", query.trim())
            if (params != null) put("params", params)
        }

        val respStr = httpPost(
            "https://music.youtube.com/youtubei/v1/search?prettyPrint=false",
            body.toString(),
            mapOf(
                "User-Agent" to webRemix.userAgent,
                "Origin" to "https://music.youtube.com",
                "Referer" to "https://music.youtube.com/"
            )
        ) ?: return emptyList()

        val root = runCatching { JSONObject(respStr) }.getOrNull() ?: return emptyList()
        val results = mutableListOf<Map<String, Any>>()
        collectRenderers(root, results, limit)
        return results
    }

    fun resolveAndCacheAudio(videoId: String, fallbackQuery: String = ""): String? {
        if (videoId.startsWith("saavn://")) {
            val saavnId = videoId.removePrefix("saavn://").trim()
            if (saavnId.isEmpty()) return null
            val target = File(cacheDir, "saavn_$saavnId.m4a")
            if (target.exists() && target.length() > 4096) {
                target.setLastModified(System.currentTimeMillis())
                return target.absolutePath
            }
            var dlUrl = saavnUrlMap[saavnId]
            if (dlUrl.isNullOrBlank()) {
                val json = httpGet(
                    "https://jiosaavn-api-privatecvc2.vercel.app/songs?id=$saavnId",
                    mapOf("User-Agent" to webRemix.userAgent)
                )
                val arr = json?.let { runCatching { JSONObject(it) }.getOrNull()?.optJSONArray("data") }
                val dls = arr?.optJSONObject(0)?.optJSONArray("downloadUrl")
                if (dls != null && dls.length() > 0) {
                    dlUrl = dls.optJSONObject(dls.length() - 1)?.optString("link")
                }
            }
            if (!dlUrl.isNullOrBlank() && downloadSimple(dlUrl, webRemix.userAgent, target)) {
                Log.i("Melopii_Nholm", "Saavn resolved $saavnId -> ${target.length()} bytes")
                pruneCacheIfNeeded()
                return target.absolutePath
            }
            return null
        }

        if (videoId.startsWith("audius://")) {
            val audId = videoId.removePrefix("audius://").trim()
            if (audId.isEmpty()) return null
            val target = File(cacheDir, "aud_$audId.mp3")
            if (target.exists() && target.length() > 4096) {
                target.setLastModified(System.currentTimeMillis())
                return target.absolutePath
            }
            val url = "https://discoveryprovider.audius.co/v1/tracks/$audId/stream?app_name=Melopii"
            if (downloadSimple(url, webRemix.userAgent, target)) {
                Log.i("Melopii_Nholm", "Audius resolved $audId -> ${target.length()} bytes")
                pruneCacheIfNeeded()
                return target.absolutePath
            }
            return null
        }

        val cleanId = videoId.removePrefix("online://").trim()
        if (cleanId.isEmpty()) return null
        val target = File(cacheDir, "$cleanId.m4a")
        if (target.exists() && target.length() > 4096) {
            target.setLastModified(System.currentTimeMillis())
            return target.absolutePath
        }

        for (client in playerClients) {
            val payload = JSONObject().apply {
                put("context", JSONObject().apply {
                    put("client", JSONObject().apply {
                        put("clientName", client.name)
                        put("clientVersion", client.version)
                        put("hl", "en")
                        put("gl", "US")
                    })
                })
                put("videoId", cleanId)
                put("contentCheckOk", true)
                put("racyCheckOk", true)
            }

            val respStr = httpPost(
                "https://www.youtube.com/youtubei/v1/player?prettyPrint=false",
                payload.toString(),
                buildMap {
                    put("User-Agent", client.userAgent)
                    client.origin?.let {
                        put("Origin", it)
                        put("Referer", "$it/")
                    }
                }
            ) ?: continue

            val root = runCatching { JSONObject(respStr) }.getOrNull() ?: continue
            val streaming = root.optJSONObject("streamingData") ?: continue
            val formats = streaming.optJSONArray("adaptiveFormats") ?: continue

            var bestUrl: String? = null
            var bestLen = -1L
            var bestBitrate = -1
            for (i in 0 until formats.length()) {
                val f = formats.optJSONObject(i) ?: continue
                val mime = f.optString("mimeType")
                val url = f.optString("url")
                if (url.isBlank()) continue
                if (mime.startsWith("audio/mp4") || mime.startsWith("audio/webm")) {
                    val br = f.optInt("bitrate", 0)
                    val isAacLc = mime.contains("mp4a.40.2")
                    val score = when {
                        isAacLc -> br + 1_000_000
                        mime.startsWith("audio/mp4") -> br + 500_000
                        else -> br
                    }
                    if (score > bestBitrate) {
                        bestBitrate = score
                        bestUrl = url
                        bestLen = f.optString("contentLength").toLongOrNull() ?: -1L
                    }
                }
            }

            if (bestUrl != null && downloadToFile(bestUrl, client.userAgent, target, bestLen)) {
                Log.i("Melopii_Nholm", "Online resolved $cleanId via ${client.name} -> ${target.length()} bytes")
                pruneCacheIfNeeded()
                return target.absolutePath
            }
            Log.w("Melopii_Nholm", "Online resolve failed for $cleanId via ${client.name}")
        }
        if (fallbackQuery.isNotBlank()) {
            val saavn = searchSaavn(fallbackQuery, 1).firstOrNull()
            val saavnPath = saavn?.get("path") as? String
            if (!saavnPath.isNullOrBlank()) {
                return resolveAndCacheAudio(saavnPath, "")
            }
            val aud = searchAudius(fallbackQuery, 1).firstOrNull()
            val audPath = aud?.get("path") as? String
            if (!audPath.isNullOrBlank()) {
                return resolveAndCacheAudio(audPath, "")
            }
        }
        return null
    }

    private fun downloadSimple(urlStr: String, ua: String, dest: File): Boolean {
        val tmp = File(dest.parentFile, "${dest.name}.tmp")
        return try {
            val conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
                instanceFollowRedirects = true
                connectTimeout = 10000
                readTimeout = 25000
                setRequestProperty("User-Agent", ua)
            }
            if (conn.responseCode !in 200..299) {
                conn.disconnect()
                return false
            }
            FileOutputStream(tmp).use { out ->
                conn.inputStream.use { inp ->
                    val buf = ByteArray(16384)
                    while (true) {
                        val n = inp.read(buf)
                        if (n <= 0) break
                        out.write(buf, 0, n)
                    }
                }
            }
            conn.disconnect()
            if (tmp.length() > 4096) {
                dest.delete()
                tmp.renameTo(dest)
            } else {
                tmp.delete()
                false
            }
        } catch (e: Exception) {
            Log.w("Melopii_Nholm", "downloadSimple err: ${e.message}")
            tmp.delete()
            false
        }
    }

    fun fetchRemoteArt(artUrl: String): ByteArray? {
        if (artUrl.isBlank()) return null
        artCache[artUrl]?.let { return it }
        return try {
            val conn = (URL(artUrl).openConnection() as HttpURLConnection).apply {
                connectTimeout = 8000
                readTimeout = 8000
                setRequestProperty("User-Agent", webRemix.userAgent)
            }
            if (conn.responseCode == 200) {
                val bytes = conn.inputStream.use { it.readBytes() }
                if (bytes.isNotEmpty()) {
                    if (artCache.size > 120) artCache.clear()
                    artCache[artUrl] = bytes
                    bytes
                } else null
            } else null
        } catch (_: Exception) {
            null
        }
    }

    fun downloadOnlineTrack(videoId: String, title: String, artist: String): String? {
        val cached = resolveAndCacheAudio(videoId) ?: return null
        val src = File(cached)
        if (!src.exists()) return null
        val musicDir = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC),
            "Melopii"
        ).apply { if (!exists()) mkdirs() }
        val safeName = "$artist - $title"
            .replace(Regex("""[\\/:*?"<>|]+"""), "_")
            .trim()
            .ifEmpty { videoId }
        val dest = File(musicDir, "$safeName.m4a")
        src.copyTo(dest, overwrite = true)
        MediaScannerConnection.scanFile(context, arrayOf(dest.absolutePath), arrayOf("audio/mp4"), null)
        return dest.absolutePath
    }

    fun getRelatedOnlineTracks(videoId: String, limit: Int = 12): List<Map<String, Any>> {
        val cleanId = videoId.removePrefix("online://").trim()
        if (cleanId.isEmpty()) return emptyList()
        val body = JSONObject().apply {
            put("context", JSONObject().apply {
                put("client", JSONObject().apply {
                    put("clientName", webRemix.name)
                    put("clientVersion", webRemix.version)
                    put("hl", "en")
                    put("gl", "US")
                })
            })
            put("videoId", cleanId)
            put("isAudioOnly", true)
        }
        val respStr = httpPost(
            "https://music.youtube.com/youtubei/v1/next?prettyPrint=false",
            body.toString(),
            mapOf(
                "User-Agent" to webRemix.userAgent,
                "Origin" to "https://music.youtube.com",
                "Referer" to "https://music.youtube.com/"
            )
        ) ?: return emptyList()
        val root = runCatching { JSONObject(respStr) }.getOrNull() ?: return emptyList()
        val out = mutableListOf<Map<String, Any>>()
        collectPanelRenderers(root, cleanId, out, limit)
        return out
    }

    private fun collectPanelRenderers(node: Any?, skipId: String, out: MutableList<Map<String, Any>>, limit: Int) {
        if (out.size >= limit || node == null) return
        when (node) {
            is JSONObject -> {
                if (node.has("playlistPanelVideoRenderer")) {
                    val r = node.getJSONObject("playlistPanelVideoRenderer")
                    val vid = r.optString("videoId")
                    if (vid.isNotBlank() && vid != skipId && out.none { it["videoId"] == vid }) {
                        val title = extractRunsText(r.optJSONObject("title")).ifBlank { "Related Track" }
                        val artist = extractRunsText(r.optJSONObject("longBylineText"))
                            .split("•").firstOrNull()?.trim().orEmpty().ifBlank { "Online Radio" }
                        val thumbs = r.optJSONObject("thumbnail")?.optJSONArray("thumbnails")
                        val artUrl = if (thumbs != null && thumbs.length() > 0) {
                            thumbs.optJSONObject(thumbs.length() - 1)?.optString("url").orEmpty()
                        } else ""
                        out.add(mapOf(
                            "id" to vid.hashCode(),
                            "videoId" to vid,
                            "path" to "online://$vid",
                            "title" to title,
                            "artist" to artist,
                            "album" to "Online Radio",
                            "durationMs" to 0L,
                            "folder" to "Online Radio",
                            "artUrl" to artUrl,
                            "isOnline" to true
                        ))
                    }
                    if (out.size >= limit) return
                }
                val keys = node.keys()
                while (keys.hasNext()) {
                    collectPanelRenderers(node.opt(keys.next()), skipId, out, limit)
                    if (out.size >= limit) return
                }
            }
            is JSONArray -> {
                for (i in 0 until node.length()) {
                    collectPanelRenderers(node.opt(i), skipId, out, limit)
                    if (out.size >= limit) return
                }
            }
        }
    }

    fun importSpotifyPlaylist(
        input: String,
        onProgress: ((matched: Int, total: Int) -> Unit)? = null
    ): Map<String, Any> {
        val id = extractSpotifyPlaylistId(input)
            ?: throw IllegalArgumentException("Invalid Spotify playlist URL or URI")

        val embedUrl = "https://open.spotify.com/embed/playlist/$id"
        val html = httpGet(embedUrl, mapOf("User-Agent" to webRemix.userAgent))
            ?: throw IllegalStateException("Could not reach Spotify")

        val match = Regex("""<script id="__NEXT_DATA__" type="application/json">(.*?)</script>""", RegexOption.DOT_MATCHES_ALL)
            .find(html) ?: throw IllegalStateException("Could not parse Spotify playlist (ensure it is public)")

        val root = JSONObject(match.groupValues[1])
        val pageProps = root.optJSONObject("props")?.optJSONObject("pageProps")
        val state = pageProps?.optJSONObject("state")
        val entity = state
            ?.optJSONObject("data")
            ?.optJSONObject("entity")
            ?: pageProps?.optJSONObject("entity")
            ?: throw IllegalStateException("Spotify playlist is empty or private")

        val playlistTitle = entity.optString("name").ifBlank {
            entity.optString("title").ifBlank { "Spotify Import" }
        }
        val trackList = entity.optJSONArray("trackList") ?: entity.optJSONArray("tracks") ?: JSONArray()
        val pairs = mutableListOf<Pair<String, String>>()
        for (i in 0 until trackList.length()) {
            val obj = trackList.optJSONObject(i) ?: continue
            val t = obj.optString("title").ifBlank { obj.optString("name") }.trim()
            var a = obj.optString("subtitle").trim()
            if (a.isEmpty()) {
                val arr = obj.optJSONArray("artists")
                if (arr != null) {
                    val names = mutableListOf<String>()
                    for (j in 0 until arr.length()) {
                        arr.optJSONObject(j)?.optString("name")?.takeIf { it.isNotBlank() }?.let { names.add(it) }
                    }
                    a = names.joinToString(", ")
                }
            }
            if (t.isNotEmpty()) pairs.add(t to a)
        }

        // Page remaining tracks beyond the 100-track embed limit using the embed session token
        if (pairs.size >= 100) {
            val token = state?.optJSONObject("settings")
                ?.optJSONObject("session")
                ?.optString("accessToken")
                ?.takeIf { it.isNotBlank() }
            if (token != null) {
                var offset = pairs.size
                while (offset < 300) {
                    val pageJson = httpGet(
                        "https://api.spotify.com/v1/playlists/$id/tracks?offset=$offset&limit=100",
                        mapOf("Authorization" to "Bearer $token", "User-Agent" to webRemix.userAgent)
                    ) ?: break
                    val pageObj = runCatching { JSONObject(pageJson) }.getOrNull() ?: break
                    val items = pageObj.optJSONArray("items") ?: break
                    if (items.length() == 0) break
                    for (k in 0 until items.length()) {
                        val tr = items.optJSONObject(k)?.optJSONObject("track") ?: continue
                        val t = tr.optString("name").trim()
                        val arr = tr.optJSONArray("artists")
                        val names = mutableListOf<String>()
                        if (arr != null) {
                            for (j in 0 until arr.length()) {
                                arr.optJSONObject(j)?.optString("name")?.takeIf { it.isNotBlank() }?.let { names.add(it) }
                            }
                        }
                        if (t.isNotEmpty()) pairs.add(t to names.joinToString(", "))
                    }
                    if (items.length() < 100) break
                    offset += items.length()
                }
            }
        }

        if (pairs.isEmpty()) throw IllegalStateException("No tracks found in Spotify playlist")

        val total = pairs.size
        val doneCount = AtomicInteger(0)
        onProgress?.invoke(0, total)
        val pool = Executors.newFixedThreadPool(6)
        val futures = pairs.map { (title, artist) ->
            pool.submit(Callable<Map<String, Any>?> {
                val q = if (artist.isNotBlank()) "$title $artist" else title
                val hit = searchOnline(q, limit = 3).firstOrNull()
                val cur = doneCount.incrementAndGet()
                onProgress?.invoke(cur, total)
                hit
            })
        }
        val matched = futures.mapNotNull { runCatching { it.get() }.getOrNull() }
        pool.shutdown()

        return mapOf(
            "name" to playlistTitle,
            "totalSource" to total,
            "tracks" to matched
        )
    }

    private fun extractSpotifyPlaylistId(input: String): String? {
        val trimmed = input.trim()
        val idRegex = Regex("""^[A-Za-z0-9]{22}$""")
        if (trimmed.startsWith("spotify:playlist:")) {
            val id = trimmed.removePrefix("spotify:playlist:").substringBefore("?").substringBefore("/")
            return if (idRegex.matches(id)) id else null
        }
        val idx = trimmed.indexOf("/playlist/")
        if (idx >= 0) {
            val rest = trimmed.substring(idx + "/playlist/".length).substringBefore("?").substringBefore("/")
            return if (idRegex.matches(rest)) rest else null
        }
        return if (idRegex.matches(trimmed)) trimmed else null
    }

    private fun downloadToFile(urlStr: String, ua: String, dest: File, contentLen: Long = -1L): Boolean {
        val tmp = File(dest.parentFile, "${dest.name}.raw")
        tmp.delete()
        val ok = try {
            FileOutputStream(tmp).use { out ->
                val chunk = 512L * 1024L
                var offset = 0L
                val maxBytes = if (contentLen > 0) contentLen else 30L * 1024L * 1024L
                while (offset < maxBytes) {
                    val end = (offset + chunk - 1).coerceAtMost(maxBytes - 1)
                    val conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
                        connectTimeout = 10000
                        readTimeout = 15000
                        setRequestProperty("User-Agent", ua)
                        setRequestProperty("Range", "bytes=$offset-$end")
                    }
                    val code = conn.responseCode
                    if (code == 416) {
                        conn.disconnect()
                        break
                    }
                    if (code !in 200..299) {
                        Log.w("Melopii_Nholm", "Chunk HTTP $code at $offset")
                        conn.disconnect()
                        return false
                    }
                    var readTotal = 0L
                    conn.inputStream.use { inp ->
                        val buf = ByteArray(16384)
                        while (true) {
                            val n = inp.read(buf)
                            if (n <= 0) break
                            out.write(buf, 0, n)
                            readTotal += n
                        }
                    }
                    conn.disconnect()
                    if (readTotal <= 0) break
                    offset += readTotal
                    if (code == 200 || readTotal < chunk) break
                }
            }
            tmp.length() > 4096
        } catch (e: Exception) {
            Log.w("Melopii_Nholm", "downloadToFile err: ${e.message}")
            false
        }

        if (!ok) {
            tmp.delete()
            return false
        }

        // Remux fragmented MP4/WebM audio into clean standard M4A for Symphonia
        if (remuxToStandardM4a(tmp, dest)) {
            tmp.delete()
            return true
        }
        return tmp.renameTo(dest)
    }

    private fun remuxToStandardM4a(src: File, dest: File): Boolean {
        val extractor = MediaExtractor()
        var muxer: MediaMuxer? = null
        return try {
            extractor.setDataSource(src.absolutePath)
            var audioTrack = -1
            var format: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val f = extractor.getTrackFormat(i)
                val mime = f.getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("audio/mp4a") || mime.startsWith("audio/aac")) {
                    audioTrack = i
                    format = f
                    break
                }
            }
            if (audioTrack < 0 || format == null) return false
            extractor.selectTrack(audioTrack)
            val tmpOut = File(dest.parentFile, "${dest.name}.mux")
            tmpOut.delete()
            muxer = MediaMuxer(tmpOut.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            val outTrack = muxer.addTrack(format)
            muxer.start()
            val buf = java.nio.ByteBuffer.allocate(256 * 1024)
            val info = MediaCodec.BufferInfo()
            while (true) {
                val size = extractor.readSampleData(buf, 0)
                if (size < 0) break
                info.offset = 0
                info.size = size
                info.presentationTimeUs = extractor.sampleTime
                info.flags = if ((extractor.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC) != 0) {
                    MediaCodec.BUFFER_FLAG_KEY_FRAME
                } else 0
                muxer.writeSampleData(outTrack, buf, info)
                extractor.advance()
            }
            muxer.stop()
            muxer.release()
            muxer = null
            if (tmpOut.length() > 4096) {
                dest.delete()
                tmpOut.renameTo(dest)
            } else {
                tmpOut.delete()
                false
            }
        } catch (e: Exception) {
            Log.w("Melopii_Nholm", "remux fallback: ${e.message}")
            false
        } finally {
            try { extractor.release() } catch (_: Exception) {}
            try { muxer?.release() } catch (_: Exception) {}
        }
    }

    private fun pruneCacheIfNeeded() {
        val files = cacheDir.listFiles()?.sortedBy { it.lastModified() } ?: return
        var total = files.sumOf { it.length() }
        val limit = 350L * 1024L * 1024L
        for (f in files) {
            if (total <= limit) break
            val len = f.length()
            if (f.delete()) total -= len
        }
    }

    private fun httpGet(urlStr: String, headers: Map<String, String>): String? {
        return try {
            val conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
                connectTimeout = 10000
                readTimeout = 15000
                headers.forEach { (k, v) -> setRequestProperty(k, v) }
            }
            if (conn.responseCode in 200..299) {
                conn.inputStream.bufferedReader().use { it.readText() }
            } else null
        } catch (_: Exception) {
            null
        }
    }

    private fun httpPost(urlStr: String, jsonBody: String, headers: Map<String, String>): String? {
        return try {
            val conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
                requestMethod = "POST"
                doOutput = true
                connectTimeout = 10000
                readTimeout = 15000
                setRequestProperty("Content-Type", "application/json")
                headers.forEach { (k, v) -> setRequestProperty(k, v) }
            }
            conn.outputStream.use { it.write(jsonBody.toByteArray(Charsets.UTF_8)) }
            if (conn.responseCode in 200..299) {
                conn.inputStream.bufferedReader().use { it.readText() }
            } else null
        } catch (_: Exception) {
            null
        }
    }
}
