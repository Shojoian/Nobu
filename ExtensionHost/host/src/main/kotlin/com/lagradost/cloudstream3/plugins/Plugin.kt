package com.lagradost.cloudstream3.plugins

import android.content.Context
import android.content.res.Resources

/**
 * The Android plugin class CloudStream extensions extend (CloudStream's app module defines it, not
 * its library). Kura calls [load] with the emulated Android context; [BasePlugin.load] is the
 * cross-platform one that extensions built for every CloudStream app override instead.
 *
 * A plugin's own settings screen ([openSettings]) is an Android view, which Kura can't show, and
 * [resources] stays null: Kura doesn't load Android resources.
 */
abstract class Plugin : BasePlugin() {
    @Throws(Throwable::class)
    open fun load(context: Context) {
        load()
    }

    var resources: Resources? = null

    var openSettings: ((context: Context) -> Unit)? = null
}
