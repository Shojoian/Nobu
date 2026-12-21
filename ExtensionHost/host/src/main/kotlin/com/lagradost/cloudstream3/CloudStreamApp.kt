package com.lagradost.cloudstream3

import android.app.Activity
import android.app.Application
import android.content.Context
import com.lagradost.cloudstream3.utils.DataStore.getKey
import com.lagradost.cloudstream3.utils.DataStore.getKeys
import com.lagradost.cloudstream3.utils.DataStore.removeKey
import com.lagradost.cloudstream3.utils.DataStore.removeKeys
import com.lagradost.cloudstream3.utils.DataStore.setKey
import uy.kohesive.injekt.Injekt
import uy.kohesive.injekt.api.get

/**
 * Stands in for the parts of CloudStream's app class that plugins call: its context and the
 * key-value store (DataStore). Opening a browser does nothing here.
 */
class CloudStreamApp {
    companion object {
        val context: Context? get() = runCatching { Injekt.get<Application>() }.getOrNull()

        fun <T : Any> getKeyClass(path: String, valueType: Class<T>): T? = context?.getKey(path, valueType)

        fun <T : Any> setKeyClass(path: String, value: T) {
            context?.setKey(path, value)
        }

        fun removeKeys(folder: String): Int? = context?.removeKeys(folder)

        fun <T> setKey(path: String, value: T) {
            context?.setKey(path, value)
        }

        fun <T> setKey(folder: String, path: String, value: T) {
            context?.setKey(folder, path, value)
        }

        inline fun <reified T : Any> getKey(path: String, defVal: T?): T? = context?.getKey(path, defVal)

        inline fun <reified T : Any> getKey(path: String): T? = context?.getKey(path)

        inline fun <reified T : Any> getKey(folder: String, path: String): T? = context?.getKey(folder, path)

        inline fun <reified T : Any> getKey(folder: String, path: String, defVal: T?): T? = context?.getKey(folder, path, defVal)

        fun getKeys(folder: String): List<String>? = context?.getKeys(folder)

        fun removeKey(folder: String, path: String) {
            context?.removeKey(folder, path)
        }

        fun removeKey(path: String) {
            context?.removeKey(path)
        }

        fun openBrowser(url: String, activity: Activity?) = Unit
    }
}

/** The app class's older name, which older plugins still call. */
class AcraApplication {
    companion object {
        val context: Context? get() = CloudStreamApp.context

        fun removeKeys(folder: String): Int? = CloudStreamApp.removeKeys(folder)

        fun <T> setKey(path: String, value: T) = CloudStreamApp.setKey(path, value)

        fun <T> setKey(folder: String, path: String, value: T) = CloudStreamApp.setKey(folder, path, value)

        inline fun <reified T : Any> getKey(path: String, defVal: T?): T? = CloudStreamApp.getKey(path, defVal)

        inline fun <reified T : Any> getKey(path: String): T? = CloudStreamApp.getKey(path)

        inline fun <reified T : Any> getKey(folder: String, path: String): T? = CloudStreamApp.getKey(folder, path)

        inline fun <reified T : Any> getKey(folder: String, path: String, defVal: T?): T? = CloudStreamApp.getKey(folder, path, defVal)
    }
}

/** Stands in for CloudStream's CommonActivity: its activity (none here) and its toasts, which are logged. */
object CommonActivity {
    var activity: Activity? = null

    fun showToast(message: Int, duration: Int? = null) = Unit

    fun showToast(message: String?, duration: Int? = null) {
        if (!message.isNullOrBlank()) println("CloudStream plugin: $message")
    }

    fun showToast(act: Activity?, message: Int, duration: Int? = null) = Unit

    fun showToast(act: Activity?, message: String?, duration: Int? = null) = showToast(message, duration)
}
