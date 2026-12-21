package nobuyomi.host.cloudstream

import android.app.Application
import android.os.Handler
import android.os.Looper
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import com.lagradost.cloudstream3.network.WebViewBackend
import com.lagradost.cloudstream3.network.WebViewResolver
import com.lagradost.nicehttp.requestCreator
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.withTimeoutOrNull
import okhttp3.Request
import uy.kohesive.injekt.Injekt
import uy.kohesive.injekt.api.get
import java.util.Collections
import java.util.concurrent.atomic.AtomicReference

/**
 * Opens pages for CloudStream's WebViewResolver in the host's web view (on iOS, the app's WKWebView),
 * the way CloudStream's Android app does: the page loads, and the first request whose address
 * matches the resolver's pattern is the answer. The host sees the page's requests but can't answer
 * them, so the page always loads from the site.
 */
object HostWebViewResolver : WebViewBackend.Backend {
    fun install() {
        WebViewBackend.current = this
    }

    override suspend fun resolve(
        resolver: WebViewResolver,
        request: Request,
        requestCallBack: (Request) -> Boolean,
    ): Pair<Request?, List<Request>> {
        val found = CompletableDeferred<Request?>()
        val extra = Collections.synchronizedList(mutableListOf<Request>())
        val view = AtomicReference<WebView?>()
        val main = Handler(Looper.getMainLooper())

        main.post {
            runCatching {
                val web = WebView(Injekt.get<Application>())
                view.set(web)
                web.settings.javaScriptEnabled = true
                web.settings.domStorageEnabled = true
                WebViewResolver.webViewUserAgent = web.settings.userAgentString
                resolver.userAgent?.let { web.settings.userAgentString = it }
                web.webViewClient = object : WebViewClient() {
                    override fun shouldInterceptRequest(page: WebView, seen: WebResourceRequest): WebResourceResponse? {
                        val address = seen.url.toString()
                        resolver.script?.let { script ->
                            main.post { page.evaluateJavascript(script) { value -> runCatching { resolver.scriptCallback?.invoke(value) } } }
                        }
                        val asRequest = runCatching { requestCreator(seen.method, address, seen.requestHeaders.orEmpty()) }.getOrNull()
                        if (resolver.interceptUrl.containsMatchIn(address)) {
                            asRequest?.let { runCatching { requestCallBack(it) } }
                            found.complete(asRequest)
                        } else if (asRequest != null && resolver.additionalUrls.any { it.containsMatchIn(address) }) {
                            extra += asRequest
                            if (runCatching { requestCallBack(asRequest) }.getOrDefault(false)) found.complete(null)
                        }
                        return null
                    }
                }
                web.loadUrl(request.url.toString(), request.headers.toMultimap().mapValues { it.value.joinToString(", ") })
            }.onFailure { found.complete(null) }
        }

        val result = withTimeoutOrNull(resolver.timeout) { found.await() }
        main.post {
            view.getAndSet(null)?.let {
                runCatching { it.stopLoading() }
                runCatching { it.destroy() }
            }
        }
        return result to synchronized(extra) { extra.toList() }
    }
}
