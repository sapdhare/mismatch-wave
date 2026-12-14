package net.mismatchwave.mismatch_wave

import org.schabi.newpipe.extractor.Image
import org.schabi.newpipe.extractor.InfoItem
import org.schabi.newpipe.extractor.NewPipe
import org.schabi.newpipe.extractor.ServiceList
import org.schabi.newpipe.extractor.StreamingService
import org.schabi.newpipe.extractor.exceptions.ContentNotAvailableException
import org.schabi.newpipe.extractor.exceptions.ReCaptchaException
import org.schabi.newpipe.extractor.kiosk.KioskInfo
import org.schabi.newpipe.extractor.playlist.PlaylistInfoItem
import org.schabi.newpipe.extractor.search.SearchInfo
import org.schabi.newpipe.extractor.services.bandcamp.extractors.BandcampExtractorHelper
import org.schabi.newpipe.extractor.services.bandcamp.extractors.BandcampStreamExtractor
import org.schabi.newpipe.extractor.services.soundcloud.linkHandler.SoundcloudSearchQueryHandlerFactory
import org.schabi.newpipe.extractor.stream.StreamInfo
import org.schabi.newpipe.extractor.stream.StreamInfoItem
import org.schabi.newpipe.extractor.linkhandler.SearchQueryHandler
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import java.io.IOException
import java.net.URLEncoder

// Pure (no Flutter) logic; the Android MethodChannel handler just calls these and maps errors with errorCode().
object ExtractorCore {
    @Volatile private var initialized = false

    @Synchronized fun init(downloader: OkHttpDownloader) {
        if (!initialized) { NewPipe.init(downloader); initialized = true }
    }

    fun service(name: String): StreamingService = when (name) {
        "soundcloud" -> ServiceList.SoundCloud
        "bandcamp" -> ServiceList.Bandcamp
        else -> throw IllegalArgumentException("unknown service $name")
    }

    fun search(service: String, query: String): List<Map<String, Any?>> {
        val s = service(service)
        val handler = if (s === ServiceList.SoundCloud) {
            s.searchQHFactory.fromQuery(query, listOf(SoundcloudSearchQueryHandlerFactory.TRACKS), "")
        } else {
            // Bandcamp's handler ignores content filters, and an unfiltered page 1 is often only albums/artists.
            // item_type=t = tracks only. URL must keep ending in "page=N" (the extractor pages by rewriting the last char).
            val url = "https://bandcamp.com/search?q=" + URLEncoder.encode(query, "UTF-8") + "&item_type=t&page=1"
            SearchQueryHandler(url, url, query, emptyList(), "")
        }
        val info = SearchInfo.getInfo(s, handler)
        return info.relatedItems.filterIsInstance<StreamInfoItem>().map(::itemMap)
    }

    suspend fun trending(service: String): List<Map<String, Any?>> {
        val s = service(service)
        val ex = s.kioskList.getDefaultKioskExtractor() // SC: "New & hot", BC: "Featured"
        ex.fetchPage()
        // KioskInfo is typed ListInfo<StreamInfoItem> but Bandcamp "Featured" really holds PlaylistInfoItems
        // (erased generics) -> never iterate it as StreamInfoItem.
        val items: List<Any?> = KioskInfo.getInfo(ex).relatedItems
        return expand(s, items)
    }

    suspend fun related(service: String, url: String): List<Map<String, Any?>> {
        val s = service(service)
        // Use the extractor directly: StreamInfo.getInfo would also resolve every SoundCloud transcoding URL.
        val ex = s.getStreamExtractor(url)
        ex.fetchPage()
        return expand(s, ex.relatedItems?.items.orEmpty()) // SC: StreamInfoItems, BC: PlaylistInfoItems (albums)
    }

    // Streams stay as-is; Bandcamp albums are opened (in parallel) and their first playable track taken.
    private suspend fun expand(s: StreamingService, items: List<Any?>, maxAlbums: Int = 8): List<Map<String, Any?>> {
        val streams = items.filterIsInstance<StreamInfoItem>().map(::itemMap)
        val albums = coroutineScope {
            items.filterIsInstance<PlaylistInfoItem>().take(maxAlbums).map { album ->
                async(Dispatchers.IO) { runCatching { firstTrack(s, album.url) }.getOrNull() }
            }.awaitAll().filterNotNull()
        }
        return streams + albums
    }

    // One request per album. PlaylistInfo.getInfo would also fetch every track page of albums with <10 tracks
    // (BandcampPlaylistExtractor loads per-track covers), which made related() take ~16 s.
    private fun firstTrack(s: StreamingService, albumUrl: String): Map<String, Any?>? {
        val album = BandcampStreamExtractor.getAlbumInfoJson(NewPipe.getDownloader().get(albumUrl).responseBody())
        val t = album.getArray("trackinfo").streamAsJsonObjects()
            .filter { !it.isNull("file") && it.getString("title_link") != null } // file null = not streamable
            .findFirst().orElse(null) ?: return null
        return mapOf(
            "url" to albumUrl.substringBefore("/album/") + t.getString("title_link"),
            "title" to t.getString("title"),
            "artist" to album.getString("artist"),
            "durationSec" to t.getDouble("duration").toLong(),
            "artworkUrl" to BandcampExtractorHelper.getImageUrl(album.getLong("art_id"), true),
        )
    }

    fun streams(service: String, url: String): Map<String, Any?> {
        val info = StreamInfo.getInfo(service(service), url)
        return mapOf(
            "url" to info.url,
            "title" to info.name,
            "artist" to info.uploaderName,
            "durationSec" to info.duration,
            "artworkUrl" to bestImage(info.thumbnails),
            "genre" to info.category.ifBlank { null },
            "tags" to info.tags,
            "audio" to info.audioStreams.map {
                mapOf(
                    "url" to it.content,
                    "isUrl" to it.isUrl,
                    "format" to it.format?.suffix,   // mp3 | opus | m4a
                    "mime" to it.format?.mimeType,
                    "bitrate" to it.averageBitrate, // kbps
                    "delivery" to it.deliveryMethod.name, // PROGRESSIVE_HTTP | HLS
                )
            },
        )
    }

    private fun itemMap(i: StreamInfoItem): Map<String, Any?> = mapOf(
        "url" to i.url,
        "title" to i.name,
        "artist" to i.uploaderName,
        "durationSec" to i.duration, // -1 = unknown (Bandcamp search results)
        "artworkUrl" to bestImage(i.thumbnails),
    )

    // Bandcamp's biggest images have HEIGHT_UNKNOWN (-1) but a known width (1200), so compare both.
    private fun bestImage(images: List<Image>): String? = images.maxByOrNull { maxOf(it.height, it.width) }?.url

    // Walk the cause chain: the extractor often wraps IOException/ReCaptchaException in ParsingException
    // (e.g. "Could not get client id" <- UnknownHostException).
    fun errorCode(t: Throwable): String = when {
        t is ContentNotAvailableException -> "unavailable" // GeographicRestriction, SoundCloudGoPlus, PaidContent, Private, AgeRestricted
        generateSequence(t) { it.cause }.any { it is IOException || it is ReCaptchaException } -> "network"
        else -> "extractor_error"
    }
}
