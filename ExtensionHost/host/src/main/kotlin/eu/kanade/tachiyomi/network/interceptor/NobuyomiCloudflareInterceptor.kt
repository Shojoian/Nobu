package eu.kanade.tachiyomi.network.interceptor

import okhttp3.Interceptor
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.Response
import java.io.IOException

// Replaces Suwayomi's CloudflareInterceptor, which hands challenges to a FlareSolverr server.
// Nobuyomi has no server: a challenge fails the request with the page's URL, the app solves it in a
// WKWebView and passes the clearance cookies back (HostApi "setCookies"), then retries.
class CloudflareInterceptor(
    setUserAgent: (String) -> Unit,
) : Interceptor {
    init {
        userAgentSetter = setUserAgent
    }

    override fun intercept(chain: Interceptor.Chain): Response {
        val response = chain.proceed(chain.request())
        if (response.code in CHALLENGE_CODES && response.header("Server") in SERVER_CHECK) {
            response.close()
            throw CloudflareChallengeException(chain.request().url.toString())
        }
        return response
    }

    companion object {
        /**
         * Changes the user agent of every request (NetworkHelper's). The app sets its web view's own,
         * since Cloudflare ties a clearance to the user agent that earned it.
         */
        @Volatile
        var userAgentSetter: ((String) -> Unit)? = null

        private val CHALLENGE_CODES = listOf(403, 503)
        private val SERVER_CHECK = arrayOf("cloudflare-nginx", "cloudflare")
    }
}

/** [url] is the challenged page: the app opens it in a web view, then passes the cookies back. */
class CloudflareChallengeException(val url: String) :
    IOException("Cloudflare challenge on ${url.toHttpUrlOrNull()?.host ?: url}. Open the site in the app's web view to pass it, then retry.")
