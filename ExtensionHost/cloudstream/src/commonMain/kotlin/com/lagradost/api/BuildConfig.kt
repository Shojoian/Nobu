package com.lagradost.api

/**
 * Stands in for the BuildConfig that CloudStream's build generates with buildkonfig. Those keys are
 * CloudStream's own (for its MyDramaList and Trakt metadata providers) and aren't shipped here, so
 * they are empty, as in an upstream build without them.
 */
object BuildConfig {
    val MDL_API_KEY: String = ""
    val TRAKT_CLIENT_ID: String = ""
}
