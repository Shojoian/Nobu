package nobuyomi.host.cloudstream

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.decodeFromJsonElement
import nobuyomi.host.ExtensionKind
import nobuyomi.host.Repo
import nobuyomi.host.RepoExtension
import nobuyomi.host.RepoSource
import okhttp3.OkHttpClient
import okhttp3.Request
import java.security.MessageDigest

/**
 * Reads CloudStream repositories: a `repo.json` that names one or more plugin lists, or a plugin list
 * itself. Each plugin becomes a [RepoExtension] whose package is [packageFor] its internal name, so
 * installs, updates and the app's extension screens treat it like any other anime extension.
 *
 * Plugins that are about torrents (the Torrent type) aren't listed: Kura doesn't do torrents.
 */
class CloudStreamRepos(private val client: OkHttpClient, private val json: Json) {

    /** The repository at [address], or null when it isn't a CloudStream repository or plugin list. */
    fun loadOrNull(address: String): Repo? {
        val url = resolve(address) ?: return null
        val file = url.substringBefore('?').substringAfterLast('/').lowercase()
        if (file in MIHON_INDEX_FILES) return null
        val element = runCatching { json.parseToJsonElement(fetch(url)) }.getOrNull() ?: return null
        return when {
            element is JsonObject && "pluginLists" in element -> {
                val repository = json.decodeFromJsonElement<Repository>(element)
                // One list that can't be read leaves the others, as in CloudStream.
                val plugins = repository.pluginLists.flatMap { list -> runCatching { plugins(fetch(list)) }.getOrDefault(emptyList()) }
                repo(url, repository.name, plugins)
            }
            isPluginList(element) -> repo(url, url.substringAfter("://").substringBefore('/'), plugins(element))
            else -> null
        }
    }

    /** The plugin [packageName] in the repository at [address], with what installing it needs. */
    fun plugin(address: String, packageName: String): SitePlugin? {
        val url = resolve(address) ?: return null
        val element = json.parseToJsonElement(fetch(url))
        val plugins = if (element is JsonObject && "pluginLists" in element) {
            json.decodeFromJsonElement<Repository>(element).pluginLists.flatMap { list ->
                runCatching { plugins(fetch(list)) }.getOrDefault(emptyList())
            }
        } else {
            plugins(element)
        }
        return plugins.firstOrNull { packageFor(it.internalName) == packageName }
    }

    private fun repo(url: String, name: String, plugins: List<SitePlugin>) = Repo(
        baseUrl = url,
        name = name,
        signingKey = null,
        extensions = plugins.filterNot { it.isTorrent }.distinctBy { it.internalName }.map { it.toRepoExtension() },
    )

    private fun isPluginList(element: JsonElement) =
        element is JsonArray && element.isNotEmpty() &&
            element.all { it is JsonObject && "internalName" in it && "url" in it }

    private fun plugins(text: String): List<SitePlugin> = plugins(json.parseToJsonElement(text))

    private fun plugins(element: JsonElement): List<SitePlugin> =
        (element as? JsonArray).orEmpty().mapNotNull { runCatching { json.decodeFromJsonElement<SitePlugin>(it) }.getOrNull() }

    /**
     * The repository's address. CloudStream also takes `cloudstreamrepo://` links and short codes
     * (resolved through the link shorteners CloudStream uses, cutt.ly and, after a "!", py.md).
     */
    private fun resolve(address: String): String? {
        val trimmed = address.trim()
        PREFIX.find(trimmed)?.let { match ->
            val rest = trimmed.removeRange(match.range)
            return if (rest.startsWith("http://") || rest.startsWith("https://")) rest else "https://$rest"
        }
        if (trimmed.startsWith("http://") || trimmed.startsWith("https://")) return trimmed
        if (!SHORT_CODE.matches(trimmed)) return null
        val (shortener, code) = if (trimmed.startsWith("!")) "https://py.md" to trimmed.drop(1) else "https://cutt.ly" to trimmed
        val noRedirects = client.newBuilder().followRedirects(false).followSslRedirects(false).build()
        val target = runCatching {
            noRedirects.newCall(Request.Builder().url("$shortener/$code").build()).execute().use { it.header("Location") }
        }.getOrNull() ?: return null
        if (target.startsWith("$shortener/404") || target.trimEnd('/') == shortener) return null
        return target
    }

    private fun fetch(url: String): String =
        client.newCall(Request.Builder().url(url).build()).execute().use { response ->
            check(response.isSuccessful) { "HTTP ${response.code} for $url" }
            response.body.string()
        }

    companion object {
        private val MIHON_INDEX_FILES = setOf("index.min.json", "index.json", "index.pb")
        private val PREFIX = Regex("^(cloudstreamrepo://|https://cs\\.repo/\\??)")
        private val SHORT_CODE = Regex("^[a-zA-Z0-9!_-]+$")

        /** The package Kura gives a CloudStream plugin: its internal name, which CloudStream keys plugins by. */
        fun packageFor(internalName: String): String =
            PACKAGE_PREFIX + internalName.replace(Regex("[^A-Za-z0-9_]"), "_")

        const val PACKAGE_PREFIX = "cloudstream."

        fun isCloudStream(packageName: String) = packageName.startsWith(PACKAGE_PREFIX)

        /** A source id that stays the same across installs, made the way Mihon makes them (MD5, 63 bits). */
        fun stableId(key: String): Long {
            val bytes = MessageDigest.getInstance("MD5").digest(key.toByteArray())
            return (0..7).map { bytes[it].toLong() and 0xff shl 8 * (7 - it) }.reduce(Long::or) and Long.MAX_VALUE
        }
    }
}

/** A CloudStream `repo.json`. */
@Serializable
data class Repository(
    val name: String,
    val description: String? = null,
    val iconUrl: String? = null,
    val manifestVersion: Int = 1,
    val pluginLists: List<String> = emptyList(),
)

/** One plugin in a CloudStream plugin list (`plugins.json`). */
@Serializable
data class SitePlugin(
    /** The `.cs3` file: the plugin's Android (dex) build, with its manifest. */
    val url: String,
    /** 0 down, 1 ok, 2 slow, 3 beta only. */
    val status: Int = 1,
    val version: Int,
    val apiVersion: Int = 1,
    val name: String,
    val internalName: String,
    val authors: List<String> = emptyList(),
    val description: String? = null,
    val repositoryUrl: String? = null,
    val tvTypes: List<String>? = null,
    val language: String? = null,
    val iconUrl: String? = null,
    val fileSize: Long? = null,
    /** "sha256-" and the `.cs3` file's hash. */
    val fileHash: String? = null,
    /** A JVM build of the plugin, which CloudStream's desktop app uses, when the repository has one. */
    val jarUrl: String? = null,
    val jarHash: String? = null,
) {
    val isTorrent: Boolean get() = tvTypes.orEmpty().any { it.equals("Torrent", ignoreCase = true) }

    val nsfw: Boolean get() = tvTypes.orEmpty().any { it.equals("NSFW", ignoreCase = true) }

    fun toRepoExtension(): RepoExtension {
        val pkg = CloudStreamRepos.packageFor(internalName)
        val lang = language?.takeIf { it.isNotBlank() } ?: "all"
        return RepoExtension(
            name = name,
            packageName = pkg,
            kind = ExtensionKind.ANIME,
            versionName = version.toString(),
            versionCode = version.toLong(),
            libVersion = 0.0,
            nsfw = nsfw,
            torrent = false,
            apkUrl = url,
            jarUrl = jarUrl,
            iconUrl = iconUrl?.replace("%size%", "128"),
            sources = listOf(RepoSource(CloudStreamRepos.stableId("$pkg/$name").toString(), name, lang)),
        )
    }
}
