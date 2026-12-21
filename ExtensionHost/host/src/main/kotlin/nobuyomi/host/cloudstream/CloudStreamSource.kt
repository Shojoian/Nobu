package nobuyomi.host.cloudstream

import com.lagradost.cloudstream3.AnimeLoadResponse
import com.lagradost.cloudstream3.DubStatus
import com.lagradost.cloudstream3.Episode
import com.lagradost.cloudstream3.EpisodeResponse
import com.lagradost.cloudstream3.LiveStreamLoadResponse
import com.lagradost.cloudstream3.LoadResponse
import com.lagradost.cloudstream3.MainAPI
import com.lagradost.cloudstream3.MainPageRequest
import com.lagradost.cloudstream3.MovieLoadResponse
import com.lagradost.cloudstream3.SearchResponse
import com.lagradost.cloudstream3.ShowStatus
import com.lagradost.cloudstream3.SubtitleFile
import com.lagradost.cloudstream3.TorrentLoadResponse
import com.lagradost.cloudstream3.TvSeriesLoadResponse
import com.lagradost.cloudstream3.TvType
import com.lagradost.cloudstream3.utils.DrmExtractorLink
import com.lagradost.cloudstream3.utils.ExtractorLink
import com.lagradost.cloudstream3.utils.ExtractorLinkType
import com.lagradost.cloudstream3.utils.Qualities
import eu.kanade.tachiyomi.animesource.AnimeCatalogueSource
import eu.kanade.tachiyomi.animesource.model.AnimeFilter
import eu.kanade.tachiyomi.animesource.model.AnimeFilterList
import eu.kanade.tachiyomi.animesource.model.AnimesPage
import eu.kanade.tachiyomi.animesource.model.SAnime
import eu.kanade.tachiyomi.animesource.model.SEpisode
import eu.kanade.tachiyomi.animesource.model.Track
import eu.kanade.tachiyomi.animesource.model.Video
import kotlinx.coroutines.withTimeout
import kotlinx.coroutines.withTimeoutOrNull
import okhttp3.Headers.Companion.toHeaders
import rx.Observable
import java.util.Collections
import java.util.concurrent.ConcurrentHashMap

/**
 * One CloudStream provider (a [MainAPI] a plugin registered), as an anime source, so the app
 * browses, opens and plays it like an Aniyomi source:
 *
 * - popular and latest are two of the provider's home page sections, picked by name; every
 *   section can be chosen with the Section filter when the search is empty
 * - a title's episodes come from its load response: a movie or live stream is one episode, and a
 *   series lists every season's episodes, dubbed ones marked
 * - an episode's videos are the links its loadLinks finds, with their subtitles; torrent and
 *   DRM-protected links are left out
 */
class CloudStreamSource(val api: MainAPI, val packageName: String) : AnimeCatalogueSource {
    override val id: Long = CloudStreamRepos.stableId("$packageName/${api.name}")
    override val name: String get() = api.name
    override val lang: String get() = api.lang.ifBlank { "all" }

    /** Home page sections with a name; a provider without a home page has none and can only search. */
    private val sections by lazy {
        if (!api.hasMainPage) emptyList() else api.mainPage
    }

    val searchOnly: Boolean get() = sections.isEmpty()

    private val popularIndex by lazy {
        sections.indexOfFirst { POPULAR.containsMatchIn(it.name) }.takeIf { it >= 0 } ?: 0
    }

    private val latestIndex: Int? by lazy {
        sections.indices.firstOrNull { it != popularIndex && LATEST.containsMatchIn(sections[it].name) }
            ?: sections.indices.firstOrNull { it != popularIndex }
    }

    override val supportsLatest: Boolean get() = latestIndex != null

    override suspend fun getPopularAnime(page: Int): AnimesPage =
        if (sections.isEmpty()) AnimesPage(emptyList(), false) else section(popularIndex, page)

    override suspend fun getLatestUpdates(page: Int): AnimesPage =
        latestIndex?.let { section(it, page) } ?: AnimesPage(emptyList(), false)

    override suspend fun getSearchAnime(page: Int, query: String, filters: AnimeFilterList): AnimesPage {
        if (query.isBlank()) {
            val chosen = filters.filterIsInstance<SectionFilter>().firstOrNull()?.state ?: popularIndex
            return if (sections.isEmpty()) AnimesPage(emptyList(), false) else section(chosen.coerceIn(sections.indices), page)
        }
        val found = timed(api.searchTimeoutMs) { api.search(query, page) } ?: return AnimesPage(emptyList(), false)
        return AnimesPage(found.items.distinctBy { it.url }.map { it.toSAnime() }, found.hasNext)
    }

    private suspend fun section(index: Int, page: Int): AnimesPage {
        val data = sections[index]
        val response = timed(api.getMainPageTimeoutMs) {
            api.getMainPage(page, MainPageRequest(data.name, data.data, data.horizontalImages))
        } ?: return AnimesPage(emptyList(), false)
        val items = response.items.flatMap { it.list }.distinctBy { it.url }
        return AnimesPage(items.map { it.toSAnime() }, response.hasNext && items.isNotEmpty())
    }

    override fun getFilterList(): AnimeFilterList =
        if (sections.size < 2) {
            AnimeFilterList(emptyList())
        } else {
            AnimeFilterList(
                listOf(
                    AnimeFilter.Header("The section is used when the search is empty"),
                    SectionFilter(sections.map { it.name.ifBlank { name } }.toTypedArray(), popularIndex),
                ),
            )
        }

    private class SectionFilter(names: Array<String>, state: Int) : AnimeFilter.Select<String>("Section", names, state)

    // ---- a title ----

    /** A title's load response, kept briefly: the app asks for details and episodes together. */
    private val loads = ConcurrentHashMap<String, Pair<Long, LoadResponse>>()

    private suspend fun load(url: String): LoadResponse {
        loads[url]?.let { (at, response) -> if (System.currentTimeMillis() - at < LOAD_REUSE_MS) return response }
        val response = timed(api.loadTimeoutMs) { api.load(url) } ?: error("$name didn't find this title.")
        loads[url] = System.currentTimeMillis() to response
        return response
    }

    override suspend fun getAnimeDetails(anime: SAnime): SAnime {
        val response = load(anime.url)
        return SAnime.create().also {
            it.url = anime.url
            it.title = response.name.ifBlank { anime.title }
            it.thumbnail_url = response.posterUrl ?: anime.thumbnail_url
            it.background_url = response.backgroundPosterUrl
            it.description = listOfNotNull(response.plot?.trim()?.takeIf { p -> p.isNotEmpty() }, response.year?.let { y -> "($y)" })
                .joinToString(" ").ifEmpty { null }
            it.genre = response.tags?.filter { t -> t.isNotBlank() }?.joinToString(", ")
            it.author = response.actors?.take(4)?.joinToString(", ") { a -> a.actor.name }?.ifEmpty { null }
            it.status = when ((response as? EpisodeResponse)?.showStatus) {
                ShowStatus.Ongoing -> SAnime.ONGOING
                ShowStatus.Completed -> SAnime.COMPLETED
                null -> if (response is MovieLoadResponse) SAnime.COMPLETED else SAnime.UNKNOWN
            }
            it.initialized = true
        }
    }

    override suspend fun getEpisodeList(anime: SAnime): List<SEpisode> {
        val response = load(anime.url)
        val episodes = when (response) {
            is MovieLoadResponse -> listOf(single(response.dataUrl, response.name, "Movie"))
            is LiveStreamLoadResponse -> listOf(single(response.dataUrl, response.name, "Live"))
            is TvSeriesLoadResponse -> series(response.episodes, response, dubbed = false)
            is AnimeLoadResponse -> {
                val byStatus = response.episodes.filterValues { it.isNotEmpty() }
                // Subtitled first; dubbed episodes are marked, so both versions can be told apart.
                val order = listOf(DubStatus.Subbed, DubStatus.None, DubStatus.Dubbed)
                order.flatMap { status ->
                    byStatus[status]?.let { series(it, response, dubbed = status == DubStatus.Dubbed && byStatus.size > 1) }.orEmpty()
                }
            }
            is TorrentLoadResponse -> throw TorrentException()
            else -> error("$name gave a kind of title Kura can't open (${response.javaClass.simpleName}).")
        }
        // Newest first, as Aniyomi sources list them.
        return episodes.reversed()
    }

    private fun single(data: String, title: String, label: String) = SEpisode.create().also {
        it.url = data
        it.name = title.ifBlank { label }
        it.episode_number = 1f
    }

    private fun series(list: List<Episode>, response: LoadResponse, dubbed: Boolean): List<SEpisode> {
        val seasonNames = (response as? EpisodeResponse)?.seasonNames.orEmpty().associateBy { it.season }
        val seasons = list.mapNotNull { it.season }.toSet()
        val sorted = list.withIndex().sortedWith(compareBy({ it.value.season ?: 0 }, { it.value.episode ?: it.index }))
        return sorted.mapIndexed { position, (index, episode) ->
            val number = episode.episode ?: (index + 1)
            val season = episode.season
            val seasonLabel = season?.takeIf { seasons.size > 1 }?.let { s ->
                seasonNames[s]?.name?.takeIf { it.isNotBlank() } ?: "Season ${seasonNames[s]?.displaySeason ?: s}"
            }
            val title = episode.name?.trim()?.takeIf { it.isNotEmpty() }
            val label = buildString {
                if (dubbed) append("Dub · ")
                if (seasonLabel != null) append(seasonLabel).append(" · ")
                append("Episode ").append(number)
                if (title != null && !title.equals("Episode $number", ignoreCase = true)) append(": ").append(title)
            }
            SEpisode.create().also {
                it.url = episode.data
                it.name = label
                // Across seasons the running position keeps the order; within one, the episode's number.
                it.episode_number = if (seasons.size > 1) (position + 1).toFloat() else number.toFloat()
                it.date_upload = episode.date ?: 0L
                it.summary = episode.description
                it.preview_url = episode.posterUrl
            }
        }
    }

    // ---- videos ----

    override suspend fun getVideoList(episode: SEpisode): List<Video> {
        val links = Collections.synchronizedList(mutableListOf<ExtractorLink>())
        val subtitles = Collections.synchronizedList(mutableListOf<SubtitleFile>())
        // Links come in as they are found; whatever was found when the time is up is used.
        withTimeoutOrNull(api.loadLinksTimeoutMs ?: LINKS_TIMEOUT_MS) {
            api.loadLinks(episode.url, false, { subtitles += it }, { links += it })
        }
        val found = synchronized(links) { links.toList() }
        val tracks = synchronized(subtitles) { subtitles.toList() }
            .distinctBy { it.url }
            .map { Track(it.url, it.lang) }
        val playable = found.filter { link ->
            link.type != ExtractorLinkType.TORRENT && link.type != ExtractorLinkType.MAGNET &&
                link !is DrmExtractorLink && link.url.isNotBlank() &&
                !link.url.startsWith("magnet:", ignoreCase = true)
        }
        if (playable.isEmpty()) {
            if (found.isNotEmpty() && found.all { it.type == ExtractorLinkType.TORRENT || it.type == ExtractorLinkType.MAGNET }) {
                throw TorrentException()
            }
            if (found.any { it is DrmExtractorLink }) error("$name only found videos protected with DRM, which Kura can't play.")
            error("$name found no videos for this episode.")
        }
        return playable.distinctBy { it.url }
            .sortedByDescending { it.quality.takeIf { q -> q != Qualities.Unknown.value } ?: 0 }
            .map { it.toVideo(tracks) }
    }

    private fun ExtractorLink.toVideo(subtitles: List<Track>): Video {
        val qualityLabel = Qualities.getStringByInt(quality)
        val title = if (qualityLabel.isEmpty() || name.contains(qualityLabel, ignoreCase = true)) name else "$name · $qualityLabel"
        val headers = getAllHeaders().filterValues { it.isNotEmpty() }
        return Video(
            videoUrl = url,
            videoTitle = title,
            resolution = quality.takeIf { it in 100..10_000 && it != Qualities.Unknown.value },
            headers = headers.toHeaders(),
            subtitleTracks = subtitles,
            audioTracks = audioTracks.map { Track(it.url, "") },
        )
    }

    // ---- unused Rx entry points (the suspend ones above are what the host calls) ----

    override suspend fun getSeasonList(anime: SAnime): List<SAnime> = emptyList()

    @Deprecated("Use the non-RxJava API instead", ReplaceWith("getPopularAnime"))
    override fun fetchPopularAnime(page: Int): Observable<AnimesPage> = throw IllegalStateException("Not used")

    @Deprecated("Use the non-RxJava API instead", ReplaceWith("getSearchAnime"))
    override fun fetchSearchAnime(page: Int, query: String, filters: AnimeFilterList): Observable<AnimesPage> =
        throw IllegalStateException("Not used")

    @Deprecated("Use the non-RxJava API instead", ReplaceWith("getLatestUpdates"))
    override fun fetchLatestUpdates(page: Int): Observable<AnimesPage> = throw IllegalStateException("Not used")

    // ---- helpers ----

    private fun SearchResponse.toSAnime() = SAnime.create().also {
        it.url = url
        it.title = name
        it.thumbnail_url = posterUrl
    }

    /** Runs a provider call with its own time limit, or [DEFAULT_TIMEOUT_MS]; a call it doesn't implement gives null. */
    private suspend fun <T> timed(limit: Long?, block: suspend () -> T?): T? =
        try {
            withTimeout(limit ?: DEFAULT_TIMEOUT_MS) { block() }
        } catch (_: NotImplementedError) {
            null
        }

    /** A torrent: Kura leaves those out. */
    class TorrentException : Exception("This is a torrent, and Kura doesn't play torrents.")

    override fun toString() = "$name (CloudStream)"

    /** The site a title's links are relative to, and where covers want to be loaded from. */
    val baseUrl: String get() = api.mainUrl

    /** Whether the provider lists adult content. */
    val nsfw: Boolean get() = TvType.NSFW in api.supportedTypes

    private companion object {
        val POPULAR = Regex("popular|trending|top|featured|hot", RegexOption.IGNORE_CASE)
        val LATEST = Regex("latest|recent|new|update|airing", RegexOption.IGNORE_CASE)
        const val LOAD_REUSE_MS = 30_000L
        const val DEFAULT_TIMEOUT_MS = 60_000L
        const val LINKS_TIMEOUT_MS = 60_000L
    }
}
