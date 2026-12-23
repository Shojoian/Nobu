package nobuyomi.host.cloudstream

import android.app.Application
import com.lagradost.cloudstream3.APIHolder
import com.lagradost.cloudstream3.MainAPI
import com.lagradost.cloudstream3.plugins.BasePlugin
import com.lagradost.cloudstream3.plugins.Plugin
import com.lagradost.cloudstream3.utils.ExtractorApi
import com.lagradost.cloudstream3.utils.extractorApis
import eu.kanade.tachiyomi.network.NetworkHelper
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import nobuyomi.host.ExtensionInstallException
import okhttp3.Request
import uy.kohesive.injekt.Injekt
import uy.kohesive.injekt.api.get
import java.io.File
import java.security.MessageDigest
import java.util.Collections
import java.util.IdentityHashMap
import java.util.zip.ZipFile

/**
 * Installs and loads CloudStream plugins.
 *
 * A plugin is a `.cs3` file: its Android (dex) build and a manifest naming its plugin class. Kura
 * reads the manifest, then uses the JVM build the repository publishes next to it (for
 * CloudStream's desktop app) when there is one, and otherwise converts the dex with dex2jar, as for
 * Aniyomi extensions. Both are checked against the hashes the plugin list gives.
 *
 * Loading creates the plugin and calls its `load`, which registers its providers ([MainAPI]) and
 * extractors with CloudStream's library, the way CloudStream's app does.
 */
object CloudStreamPlugins {
    private val network by lazy { Injekt.get<NetworkHelper>() }
    private val json by lazy { Injekt.get<Json>() }

    /** What a `.cs3` file's `manifest.json` says. */
    @Serializable
    data class Manifest(
        val name: String? = null,
        val pluginClassName: String? = null,
        val version: Int? = null,
        val requiresResources: Boolean = false,
    )

    /** The plugin class and how its JAR was made, once [plugin] is in [jar]. */
    data class Installed(val pluginClassName: String, val name: String, val fromJvmBuild: Boolean)

    /**
     * Downloads [plugin] into [jar]: the JVM build when the repository has one (and its hash matches),
     * otherwise the `.cs3` converted with dex2jar.
     */
    fun install(plugin: SitePlugin, jar: File, forceDex2jar: Boolean = false): Installed {
        val dir = jar.parentFile
        val cs3 = File(dir, jar.nameWithoutExtension + ".cs3")
        try {
            download(plugin.url, cs3)
            checkHash(cs3, plugin.fileHash, plugin.name)
            val manifest = manifest(cs3, plugin.name)
            val className = manifest.pluginClassName!!
            val usedJvmBuild = plugin.jarUrl?.takeUnless { forceDex2jar }
                ?.let { url -> runCatching { installJvmBuild(url, plugin, className, jar) }.isSuccess } ?: false
            if (!usedJvmBuild) convert(cs3, jar, plugin.name)
            return Installed(className, manifest.name ?: plugin.name, usedJvmBuild)
        } finally {
            cs3.delete()
        }
    }

    /** Converts a `.cs3` file the person picked into [jar]. */
    fun installFile(cs3: File, jar: File): Installed {
        val manifest = manifest(cs3, cs3.nameWithoutExtension)
        convert(cs3, jar, manifest.name ?: cs3.nameWithoutExtension)
        return Installed(manifest.pluginClassName!!, manifest.name ?: cs3.nameWithoutExtension, fromJvmBuild = false)
    }

    /** The `.cs3` file's manifest, which must name the plugin class. */
    fun manifest(cs3: File, name: String): Manifest {
        val manifest = runCatching {
            ZipFile(cs3).use { zip ->
                val entry = zip.getEntry("manifest.json") ?: error("it has no manifest.json")
                json.decodeFromString<Manifest>(zip.getInputStream(entry).bufferedReader().readText())
            }
        }.getOrElse { throw ExtensionInstallException("$name isn't a CloudStream plugin (${it.message}).") }
        if (manifest.pluginClassName.isNullOrBlank()) throw ExtensionInstallException("$name doesn't name its plugin class.")
        return manifest
    }

    private fun convert(cs3: File, jar: File, name: String) {
        jar.delete()
        runCatching { nobuyomi.host.ApkConverter.convert(cs3, jar) }.getOrElse {
            throw ExtensionInstallException("$name couldn't be converted to run here (${it.message}).")
        }
    }

    private fun installJvmBuild(url: String, plugin: SitePlugin, className: String, jar: File) {
        download(url, jar)
        try {
            checkHash(jar, plugin.jarHash, plugin.name)
            val hasClass = ZipFile(jar).use { it.getEntry(className.replace('.', '/') + ".class") != null }
            check(hasClass) { "the JVM build doesn't have $className" }
        } catch (e: Throwable) {
            jar.delete()
            throw e
        }
    }

    /** CloudStream's hashes read "sha256-" and the hex digest. */
    private fun checkHash(file: File, expected: String?, name: String) {
        if (expected.isNullOrBlank()) return
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                digest.update(buffer, 0, read)
            }
        }
        val actual = "sha256-" + digest.digest().joinToString("") { "%02x".format(it) }
        if (!actual.equals(expected.trim(), ignoreCase = true)) {
            throw ExtensionInstallException("$name didn't download as its repository describes it (the file's hash doesn't match).")
        }
    }

    private fun download(url: String, to: File) {
        network.client.newCall(Request.Builder().url(url).build()).execute().use { response ->
            if (!response.isSuccessful) throw ExtensionInstallException("Download failed (HTTP ${response.code}): $url")
            to.outputStream().use { response.body.byteStream().copyTo(it) }
        }
    }

    // ---- loading ----

    private class Registered(val providers: List<MainAPI>, val extractors: List<ExtractorApi>)

    private val registered = HashMap<String, Registered>()

    @Volatile
    private var networkReady = false

    /**
     * Creates the plugin [className] from [loader] and loads it. Returns the providers it registered.
     * Loads run one at a time, since plugins register into the library's shared lists.
     */
    @Synchronized
    fun load(packageName: String, className: String, loader: ClassLoader, jar: File): List<MainAPI> {
        useHostNetwork()
        unload(packageName)
        val providersBefore = APIHolder.allProviders.withLock { APIHolder.allProviders.toList() }.identities()
        val extractorsBefore = extractorApis.withLock { extractorApis.toList() }.identities()

        val plugin = Class.forName(className, true, loader).getDeclaredConstructor().newInstance() as? BasePlugin
            ?: throw ExtensionInstallException("$className isn't a CloudStream plugin.")
        plugin.filename = jar.absolutePath
        if (plugin is Plugin) plugin.load(Injekt.get<Application>()) else plugin.load()

        val providers = APIHolder.allProviders.withLock { APIHolder.allProviders.toList() }.filter { it !in providersBefore }
        val extractors = extractorApis.withLock { extractorApis.toList() }.filter { it !in extractorsBefore }
        registered[packageName] = Registered(providers, extractors)
        providers.forEach { runCatching { it.init() } }
        return providers
    }

    /** Takes a plugin's providers and extractors out of the library's lists. */
    @Synchronized
    fun unload(packageName: String) {
        val previous = registered.remove(packageName) ?: return
        previous.providers.forEach { api ->
            APIHolder.allProviders.remove(api)
            runCatching { APIHolder.removePluginMapping(api) }
        }
        previous.extractors.forEach { extractorApis.remove(it) }
    }

    /**
     * Gives CloudStream's shared `app` client the host's network stack: its cookies, DNS over HTTPS,
     * Cloudflare handling and, on iOS, Apple's TLS, and the web view's user agent, which Cloudflare's
     * clearance is tied to. NewPipe, for YouTube, gets a downloader over the same client, and
     * WebViewResolver the host's web view.
     */
    private fun useHostNetwork() {
        if (networkReady) return
        val client = com.lagradost.cloudstream3.app
        client.baseClient = network.client
        client.defaultHeaders = client.defaultHeaders + ("user-agent" to network.defaultUserAgentProvider())
        runCatching { org.schabi.newpipe.extractor.NewPipe.init(HostNewPipeDownloader(network.client)) }
        HostWebViewResolver.install()
        networkReady = true
    }

    /** The same objects, compared by identity (providers and extractors don't define equality). */
    private fun <T : Any> List<T>.identities(): Set<T> = toCollection(Collections.newSetFromMap(IdentityHashMap<T, Boolean>()))
}
