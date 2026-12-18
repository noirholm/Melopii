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
import org.schabi.newpipe.extractor.MediaFormat as NpMediaFormat
import org.schabi.newpipe.extractor.NewPipe
import org.schabi.newpipe.extractor.ServiceList
import org.schabi.newpipe.extractor.downloader.Downloader
import org.schabi.newpipe.extractor.downloader.Request
import org.schabi.newpipe.extractor.downloader.Response
import org.schabi.newpipe.extractor.stream.StreamInfoItem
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

    @Volatile
    private var newPipeReady = false

    @Volatile
    private var cachedHiFiApi: List<String> = emptyList()
    @Volatile
    private var cachedHiFiStream: List<String> = emptyList()

    private val defaultHiFiApi = listOf(
        "https://arran.monochrome.tf",
        "https://api.monochrome.tf",
        "https://tidal.kinoplus.online",
        "https://wolf.qqdl.site",
        "https://hund.qqdl.site"
    )
    private val defaultHiFiStream = listOf(
        "https://arran.monochrome.tf",
        "https://hifi.p1nkhamster.xyz",
        "https://wolf.qqdl.site",
        "https://hund.qqdl.site"
    )

    private fun ensureMonochromeInstances() {
        if (cachedHiFiApi.isNotEmpty() && cachedHiFiStream.isNotEmpty()) return
        val json = httpGet("https://monochrome.st/instances.json", mapOf("User-Agent" to webRemix.userAgent), connectTimeoutMs = 3500)
        val root = json?.let { runCatching { JSONObject(it) }.getOrNull() }
        val apis = mutableListOf<String>()
        val streams = mutableListOf<String>()
        root?.optJSONArray("api")?.let { arr ->
            for (i in 0 until arr.length()) {
                val u = arr.optString(i).trimEnd('/')
                if (u.startsWith("http")) apis.add(u)
            }
        }
        root?.optJSONArray("streaming")?.let { arr ->
            for (i in 0 until arr.length()) {
                val u = arr.optString(i).trimEnd('/')
                if (u.startsWith("http")) streams.add(u)
            }
        }
        cachedHiFiApi = if (apis.isNotEmpty()) apis else defaultHiFiApi
        cachedHiFiStream = if (streams.isNotEmpty()) streams else defaultHiFiStream
    }

    private class NewPipeDownloader(private val ua: String) : Downloader() {
        override fun execute(request: Request): Response {
            val conn = (URL(request.url()).openConnection() as HttpURLConnection).apply {
                instanceFollowRedirects = true
                connectTimeout = 10000
                readTimeout = 15000
                requestMethod = request.httpMethod()
                setRequestProperty("User-Agent", ua)
                request.headers().forEach { (k, vals) ->
                    if (vals.isNotEmpty()) setRequestProperty(k, vals.joinToString(", "))
                }
                val body = request.dataToSend()
                if (body != null && body.isNotEmpty()) {
                    doOutput = true
                    outputStream.use { it.write(body) }
                }
            }
            val code = conn.responseCode
            val msg = conn.responseMessage ?: ""
            val headers = conn.headerFields.filterKeys { it != null }
            val respBody = runCatching {
                val stream = if (code in 200..399) conn.inputStream else conn.errorStream
                stream?.bufferedReader()?.use { it.readText() } ?: ""
            }.getOrDefault("")
            val latestUrl = conn.url?.toString() ?: request.url()
            conn.disconnect()
            return Response(code, msg, headers, respBody, latestUrl)
        }
    }

    private fun ensureNewPipeInit() {
        if (newPipeReady) return
        synchronized(this) {
            if (!newPipeReady) {
                runCatching {
                    NewPipe.init(NewPipeDownloader(webRemix.userAgent))
                    newPipeReady = true
                }.onFailure {
                    Log.w("Melopii_Nholm", "NewPipe init error: ${it.message}")
                }
            }
        }
    }

    private fun decodeHtml(s: String): String {
        return s.replace("&amp;", "&")
            .replace("&quot;", "\"")
            .replace("&#039;", "'")
            .replace("&lt;", "<")
            .replace("&gt;", ">")
    }

    fun searchOnline(query: String, limit: Int = 25, hl: String = "en", gl: String = "US"): List<Map<String, Any>> {
        if (query.isBlank()) return emptyList()
        val pool = Executors.newFixedThreadPool(4)
        val ytFuture = pool.submit(Callable<List<Map<String, Any>>> {
            val yt = searchOnlineInternal(query, limit.coerceAtMost(15), "EgWKAQIIAWoKEAMQBBAJEAoQBQ==", hl, gl)
                .ifEmpty { searchOnlineInternal(query, limit.coerceAtMost(15), null, hl, gl) }
            if (yt.isNotEmpty()) yt else searchYtViaNewPipe(query, limit.coerceAtMost(12))
        })
        val saavnFuture = pool.submit(Callable<List<Map<String, Any>>> {
            searchSaavn(query, limit.coerceAtMost(15))
        })
        val hifiFuture = pool.submit(Callable<List<Map<String, Any>>> {
            searchHiFi(query, 8)
        })
        val audiusFuture = pool.submit(Callable<List<Map<String, Any>>> {
            searchAudius(query, 8)
        })

        val saavnHits = runCatching { saavnFuture.get() }.getOrDefault(emptyList())
        val ytHits = runCatching { ytFuture.get() }.getOrDefault(emptyList())
        val hifiHits = runCatching { hifiFuture.get() }.getOrDefault(emptyList())
        val audiusHits = runCatching { audiusFuture.get() }.getOrDefault(emptyList())
        pool.shutdown()

        val seen = HashSet<String>()
        val merged = mutableListOf<Map<String, Any>>()
        fun addUnique(list: List<Map<String, Any>>) {
            for (item in list) {
                if (merged.size >= limit) break
                val t = (item["title"] as? String ?: "").lowercase().replace(Regex("[^a-z0-9]"), "")
                val a = (item["artist"] as? String ?: "").lowercase().replace(Regex("[^a-z0-9]"), "")
                val key = "$t|$a"
                if (t.isNotEmpty() && seen.add(key)) {
                    merged.add(item)
                }
            }
        }
        // Interleave top mainstream hits from YT Music + JioSaavn + Monochrome HiFi + Audius
        addUnique(ytHits.take(6))
        addUnique(saavnHits.take(6))
        addUnique(hifiHits.take(4))
        addUnique(ytHits.drop(6))
        addUnique(saavnHits.drop(6))
        addUnique(audiusHits)
        return merged.take(limit)
    }

    fun searchYtViaNewPipe(query: String, limit: Int = 12): List<Map<String, Any>> {
        ensureNewPipeInit()
        return runCatching {
            val ext = ServiceList.YouTube.getSearchExtractor(query.trim(), listOf("music_songs"), null)
            ext.fetchPage()
            val out = mutableListOf<Map<String, Any>>()
            for (item in ext.initialPage.items) {
                if (out.size >= limit) break
                if (item !is StreamInfoItem) continue
                val url = item.url ?: continue
                val vid = Regex("[?&]v=([a-zA-Z0-9_-]{6,})").find(url)?.groupValues?.get(1) ?: continue
                val title = item.name?.takeIf { it.isNotBlank() } ?: continue
                val artist = item.uploaderName?.takeIf { it.isNotBlank() } ?: "YouTube Music"
                val durMs = if (item.duration > 0) item.duration * 1000L else 0L
                val artUrl = item.thumbnails.lastOrNull()?.url.orEmpty()
                out.add(mapOf(
                    "id" to vid.hashCode(),
                    "videoId" to "online://$vid",
                    "path" to "online://$vid",
                    "title" to title,
                    "artist" to artist,
                    "album" to "YT Music Stream",
                    "durationMs" to durMs,
                    "folder" to "Online Streams",
                    "artUrl" to artUrl,
                    "isOnline" to true
                ))
            }
            out
        }.getOrDefault(emptyList())
    }

    fun searchHiFi(query: String, limit: Int = 8): List<Map<String, Any>> {
        ensureMonochromeInstances()
        val enc = java.net.URLEncoder.encode(query.trim(), "UTF-8")
        for (base in cachedHiFiApi.take(4)) {
            val json = httpGet("$base/search/?s=$enc", mapOf("User-Agent" to webRemix.userAgent), connectTimeoutMs = 2500)
                ?: continue
            val root = runCatching { JSONObject(json) }.getOrNull() ?: continue
            val items = root.optJSONObject("data")?.optJSONArray("items")
                ?: root.optJSONArray("items")
                ?: continue
            val out = mutableListOf<Map<String, Any>>()
            for (i in 0 until items.length().coerceAtMost(limit)) {
                val t = items.optJSONObject(i) ?: continue
                val id = t.optString("id").takeIf { it.isNotBlank() } ?: continue
                val title = t.optString("title").takeIf { it.isNotBlank() } ?: continue
                val artist = t.optJSONObject("artist")?.optString("name")
                    ?: t.optJSONArray("artists")?.optJSONObject(0)?.optString("name")
                    ?: "HiFi Stream"
                val albumObj = t.optJSONObject("album")
                val album = albumObj?.optString("title").orEmpty().ifBlank { "HiFi Lossless" }
                val coverUuid = albumObj?.optString("cover").orEmpty()
                val artUrl = if (coverUuid.isNotBlank()) {
                    "https://resources.tidal.com/images/${coverUuid.replace('-', '/')}/640x640.jpg"
                } else ""
                val durMs = t.optLong("duration", 0L) * 1000L
                out.add(mapOf(
                    "id" to id.hashCode(),
                    "videoId" to "hifi://$id",
                    "path" to "hifi://$id",
                    "title" to title,
                    "artist" to artist,
                    "album" to album,
                    "durationMs" to durMs,
                    "folder" to "Online Streams",
                    "artUrl" to artUrl,
                    "isOnline" to true
                ))
            }
            if (out.isNotEmpty()) return out
        }
        return emptyList()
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

    fun getHomeFeed(regionCode: String = "GLOBAL", hl: String = "en"): List<Map<String, Any>> {
        val sections: List<Pair<String, () -> List<Map<String, Any>>>> = when (regionCode.uppercase()) {
            "BD" -> listOf(
                "Bangladesh Top Hits" to {
                    (searchSaavn("Pritom Hasan", 6) + searchSaavn("Tahsan", 6)).distinctBy { it["path"] }
                },
                "Bangla & Desi Favorites" to { searchSaavn("Arijit Singh", 10) },
                "Global Mainstream" to { searchSaavn("The Weeknd", 10) },
                "Electronic & Indie" to { getAudiusTrending("Electronic", 10) }
            )
            "IN" -> listOf(
                "Bollywood & Hindi Hits" to { searchSaavn("Arijit Singh", 10) },
                "Tamil & Telugu Hits" to {
                    (searchSaavn("Anirudh Ravichander", 6) + searchSaavn("Sid Sriram", 6)).distinctBy { it["path"] }
                },
                "Global Mainstream" to { searchSaavn("The Weeknd", 10) },
                "Electronic & Indie" to { getAudiusTrending("Electronic", 10) }
            )
            "JP" -> listOf(
                "J-Pop & Anime Hits" to {
                    (searchOnline("YOASOBI", 6) + searchOnline("Ado", 6)).distinctBy { it["path"] }
                },
                "Tokyo City Pop & Lo-Fi" to { searchOnline("Kenshi Yonezu", 10) },
                "Global Mainstream" to { searchSaavn("The Weeknd", 8) },
                "Electronic" to { getAudiusTrending("Electronic", 10) }
            )
            "KR" -> listOf(
                "K-Pop Charts" to {
                    (searchOnline("NewJeans", 6) + searchOnline("IU", 6)).distinctBy { it["path"] }
                },
                "K-R&B & Chill" to { searchOnline("BTS", 10) },
                "Global Mainstream" to { searchSaavn("Taylor Swift", 8) },
                "Electronic" to { getAudiusTrending("Electronic", 10) }
            )
            "ID" -> listOf(
                "Indonesia Top Hits" to {
                    (searchOnline("Tulus", 6) + searchOnline("Mahalini", 6)).distinctBy { it["path"] }
                },
                "Global Mainstream" to { searchSaavn("The Weeknd", 10) },
                "Chill & Indie" to { getAudiusTrending("Electronic", 10) }
            )
            "FR" -> listOf(
                "French Pop & Electro" to {
                    (searchOnline("Stromae", 6) + searchOnline("Indila", 6)).distinctBy { it["path"] }
                },
                "Global Mainstream" to { searchSaavn("The Weeknd", 10) },
                "Electronic" to { getAudiusTrending("Electronic", 10) }
            )
            else -> listOf(
                "Global Mainstream Hits" to {
                    (searchSaavn("The Weeknd", 6) + searchSaavn("Taylor Swift", 6)).distinctBy { it["path"] }
                },
                "Trending Pop & R&B" to { searchSaavn("Sabrina Carpenter", 10) },
                "Desi & World Hits" to { searchSaavn("Arijit Singh", 10) },
                "Electronic & Indie" to { getAudiusTrending("Electronic", 10) }
            )
        }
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

    private fun searchOnlineInternal(query: String, limit: Int, params: String?, hl: String = "en", gl: String = "US"): List<Map<String, Any>> {
        val body = JSONObject().apply {
            put("context", JSONObject().apply {
                put("client", JSONObject().apply {
                    put("clientName", webRemix.name)
                    put("clientVersion", webRemix.version)
                    put("hl", hl)
                    put("gl", if (gl == "GLOBAL") "US" else gl)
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
            if (fallbackQuery.isNotBlank()) {
                return resolveViaFailover(fallbackQuery, skipSaavn = true)
            }
            return null
        }

        if (videoId.startsWith("hifi://")) {
            val hifiId = videoId.removePrefix("hifi://").trim()
            if (hifiId.isEmpty()) return null
            val target = File(cacheDir, "hifi_$hifiId.m4a")
            if (target.exists() && target.length() > 4096) {
                target.setLastModified(System.currentTimeMillis())
                return target.absolutePath
            }
            if (resolveHiFiTrack(hifiId, target)) {
                pruneCacheIfNeeded()
                return target.absolutePath
            }
            if (fallbackQuery.isNotBlank()) {
                return resolveViaFailover(fallbackQuery, skipHiFi = true)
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
            if (fallbackQuery.isNotBlank()) {
                return resolveViaFailover(fallbackQuery, skipAudius = true)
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

        // Primary for YouTube / YT Music: NewPipeExtractor on-device JS deciphering
        if (extractYtAudioViaNewPipe(cleanId, target)) {
            Log.i("Melopii_Nholm", "NewPipe resolved $cleanId -> ${target.length()} bytes")
            pruneCacheIfNeeded()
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
            return resolveViaFailover(fallbackQuery, skipYt = true)
        }
        return null
    }

    private fun resolveViaFailover(
        query: String,
        skipSaavn: Boolean = false,
        skipYt: Boolean = false,
        skipHiFi: Boolean = false,
        skipAudius: Boolean = false
    ): String? {
        if (!skipSaavn) {
            val p = searchSaavn(query, 1).firstOrNull()?.get("path") as? String
            if (!p.isNullOrBlank()) resolveAndCacheAudio(p, "")?.let { return it }
        }
        if (!skipYt) {
            val p = searchYtViaNewPipe(query, 1).firstOrNull()?.get("path") as? String
            if (!p.isNullOrBlank()) resolveAndCacheAudio(p, "")?.let { return it }
        }
        if (!skipHiFi) {
            val p = searchHiFi(query, 1).firstOrNull()?.get("path") as? String
            if (!p.isNullOrBlank()) resolveAndCacheAudio(p, "")?.let { return it }
        }
        if (!skipAudius) {
            val p = searchAudius(query, 1).firstOrNull()?.get("path") as? String
            if (!p.isNullOrBlank()) resolveAndCacheAudio(p, "")?.let { return it }
        }
        return null
    }

    private fun extractYtAudioViaNewPipe(videoId: String, target: File): Boolean {
        ensureNewPipeInit()
        return runCatching {
            val ext = ServiceList.YouTube.getStreamExtractor("https://music.youtube.com/watch?v=$videoId")
            ext.fetchPage()
            val best = ext.audioStreams
                .filter { it.content.isNotBlank() }
                .sortedWith(compareByDescending<org.schabi.newpipe.extractor.stream.AudioStream> {
                    if (it.format == NpMediaFormat.M4A) 1 else 0
                }.thenByDescending { it.averageBitrate })
                .firstOrNull() ?: return false
            val dest = if (best.format == NpMediaFormat.M4A) target else File(target.parentFile, "$videoId.webm")
            if (downloadSimple(best.content, webRemix.userAgent, dest)) {
                if (dest != target) dest.copyTo(target, overwrite = true)
                return target.exists() && target.length() > 4096
            }
            false
        }.onFailure {
            Log.w("Melopii_Nholm", "NewPipe stream failed for $videoId: ${it.message}")
        }.getOrDefault(false)
    }

    private fun resolveHiFiTrack(trackId: String, target: File): Boolean {
        ensureMonochromeInstances()
        for (base in cachedHiFiStream.take(5)) {
            for (q in listOf("HIGH", "LOSSLESS")) {
                val json = httpGet("$base/track/?id=$trackId&quality=$q", mapOf("User-Agent" to webRemix.userAgent), connectTimeoutMs = 2500)
                    ?: continue
                val root = runCatching { JSONObject(json) }.getOrNull() ?: continue
                var streamUrl = root.optString("OriginalTrackUrl").takeIf { it.startsWith("http") }
                    ?: root.optJSONObject("data")?.optString("OriginalTrackUrl")?.takeIf { it.startsWith("http") }
                if (streamUrl.isNullOrBlank()) {
                    val manifestB64 = root.optJSONObject("data")?.optString("manifest")
                        ?: root.optString("manifest")
                    if (manifestB64.isNotBlank()) {
                        val decoded = runCatching {
                            String(android.util.Base64.decode(manifestB64, android.util.Base64.DEFAULT))
                        }.getOrNull()
                        val mJson = decoded?.let { runCatching { JSONObject(it) }.getOrNull() }
                        streamUrl = mJson?.optJSONArray("urls")?.optString(0)?.takeIf { it.startsWith("http") }
                    }
                }
                if (!streamUrl.isNullOrBlank() && downloadSimple(streamUrl, webRemix.userAgent, target)) {
                    Log.i("Melopii_Nholm", "HiFi resolved $trackId via $base ($q) -> ${target.length()} bytes")
                    return true
                }
            }
        }
        return false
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
        val fbQuery = "$title $artist".trim()
        val cached = resolveAndCacheAudio(videoId, fbQuery) ?: return null
        val src = File(cached)
        if (!src.exists() || src.length() <= 4096) return null
        val ext = src.extension.lowercase().ifBlank { "m4a" }
        val mime = when (ext) {
            "mp3" -> "audio/mpeg"
            "webm" -> "audio/webm"
            "flac" -> "audio/flac"
            else -> "audio/mp4"
        }
        val safeTitle = title.ifBlank { "Melopii Track" }
        val safeArtist = artist.ifBlank { "Unknown Artist" }
        val safeName = "$safeArtist - $safeTitle"
            .replace(Regex("""[\\/:*?"<>|]+"""), "_")
            .trim()
            .ifEmpty { videoId.replace(Regex("""[^a-zA-Z0-9_-]"""), "_") }
        val fileName = "$safeName.$ext"

        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.Q) {
            return runCatching {
                val resolver = context.contentResolver
                val values = android.content.ContentValues().apply {
                    put(android.provider.MediaStore.Audio.Media.DISPLAY_NAME, fileName)
                    put(android.provider.MediaStore.Audio.Media.MIME_TYPE, mime)
                    put(android.provider.MediaStore.Audio.Media.TITLE, safeTitle)
                    put(android.provider.MediaStore.Audio.Media.ARTIST, safeArtist)
                    put(android.provider.MediaStore.Audio.Media.ALBUM, "Melopii Downloads")
                    put(android.provider.MediaStore.Audio.Media.RELATIVE_PATH, "${Environment.DIRECTORY_MUSIC}/menopii-pii")
                    put(android.provider.MediaStore.Audio.Media.IS_PENDING, 1)
                }
                val uri = resolver.insert(android.provider.MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, values)
                    ?: return@runCatching null
                resolver.openOutputStream(uri)?.use { out ->
                    src.inputStream().use { inp -> inp.copyTo(out) }
                    out.flush()
                }
                values.clear()
                values.put(android.provider.MediaStore.Audio.Media.IS_PENDING, 0)
                resolver.update(uri, values, null, null)
                "${Environment.DIRECTORY_MUSIC}/menopii-pii/$fileName"
            }.getOrNull()
        }

        val musicDir = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC),
            "menopii-pii"
        ).apply { if (!exists()) mkdirs() }
        val dest = File(musicDir, fileName)
        src.copyTo(dest, overwrite = true)
        MediaScannerConnection.scanFile(context, arrayOf(dest.absolutePath), arrayOf(mime), null)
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

    private fun httpGet(urlStr: String, headers: Map<String, String>, connectTimeoutMs: Int = 10000): String? {
        return try {
            val conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
                connectTimeout = connectTimeoutMs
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
