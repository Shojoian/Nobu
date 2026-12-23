package com.lagradost.cloudstream3.network

import com.lagradost.nicehttp.requestCreator
import kotlinx.coroutines.runBlocking
import okhttp3.Interceptor
import okhttp3.Request
import okhttp3.Response

/**
 * CloudStream's WebViewResolver for the extension host, in place of upstream's JVM one (which has no
 * web view). It opens the page in a web view the host provides ([WebViewBackend]) and returns the
 * first request whose address matches [interceptUrl], with the ones matching [additionalUrls], as on
 * Android. With no web view, it finds nothing.
 */
actual class WebViewResolver actual constructor(
    val interceptUrl: Regex,
    val additionalUrls: List<Regex>,
    val userAgent: String?,
    val useOkhttp: Boolean,
    val script: String?,
    val scriptCallback: ((String) -> Unit)?,
    val timeout: Long,
) : Interceptor {

    actual companion object {
        actual val DEFAULT_TIMEOUT = 60_000L
        actual var webViewUserAgent: String? = null
    }

    override fun intercept(chain: Interceptor.Chain): Response {
        val request = chain.request()
        val resolved = runBlocking { resolveUsingWebView(request).first }
        return chain.proceed(resolved ?: request)
    }

    actual suspend fun resolveUsingWebView(
        url: String,
        referer: String?,
        method: String,
        requestCallBack: (Request) -> Boolean,
    ): Pair<Request?, List<Request>> = resolveUsingWebView(url, referer, emptyMap(), method, requestCallBack)

    actual suspend fun resolveUsingWebView(
        url: String,
        referer: String?,
        headers: Map<String, String>,
        method: String,
        requestCallBack: (Request) -> Boolean,
    ): Pair<Request?, List<Request>> {
        val request = try {
            requestCreator(method, url, referer = referer, headers = headers)
        } catch (_: IllegalArgumentException) {
            return null to emptyList()
        }
        return resolveUsingWebView(request, requestCallBack)
    }

    actual suspend fun resolveUsingWebView(
        request: Request,
        requestCallBack: (Request) -> Boolean,
    ): Pair<Request?, List<Request>> {
        val backend = WebViewBackend.current ?: return null to emptyList()
        return backend.resolve(this, request, requestCallBack)
    }
}

/** The web view the host gives [WebViewResolver]. */
object WebViewBackend {
    @Volatile
    var current: Backend? = null

    interface Backend {
        suspend fun resolve(
            resolver: WebViewResolver,
            request: Request,
            requestCallBack: (Request) -> Boolean,
        ): Pair<Request?, List<Request>>
    }
}
