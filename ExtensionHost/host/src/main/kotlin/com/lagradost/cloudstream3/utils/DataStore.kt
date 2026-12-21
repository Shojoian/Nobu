@file:OptIn(com.lagradost.cloudstream3.InternalAPI::class)

package com.lagradost.cloudstream3.utils

import android.content.Context
import android.content.SharedPreferences
import com.lagradost.cloudstream3.utils.AppUtils.toJsonLiteral

/**
 * Stands in for the key-value store in CloudStream's app, which plugins keep their settings in
 * (often through CloudStreamApp.getKey and setKey). Values are JSON in one SharedPreferences file,
 * as in the app, here in the host's emulated Android storage.
 */
object DataStore {
    private const val PREFERENCES_NAME = "rebuild_preference"

    fun Context.getSharedPrefs(): SharedPreferences = getSharedPreferences(PREFERENCES_NAME, Context.MODE_PRIVATE)

    fun Context.getDefaultSharedPrefs(): SharedPreferences = getSharedPreferences(packageName + "_preferences", Context.MODE_PRIVATE)

    fun getFolderName(folder: String, path: String): String = "$folder/$path"

    fun Context.getKeys(folder: String): List<String> {
        val prefix = folder.trimEnd('/') + "/"
        return getSharedPrefs().all.keys.filter { it.startsWith(prefix) }
    }

    fun Context.removeKey(folder: String, path: String) = removeKey(getFolderName(folder, path))

    fun Context.containsKey(folder: String, path: String): Boolean = containsKey(getFolderName(folder, path))

    fun Context.containsKey(path: String): Boolean = getSharedPrefs().contains(path)

    fun Context.removeKey(path: String) {
        runCatching { getSharedPrefs().edit().remove(path).apply() }
    }

    fun Context.removeKeys(folder: String): Int {
        val keys = getKeys("$folder/")
        return runCatching {
            val editor = getSharedPrefs().edit()
            keys.forEach { editor.remove(it) }
            editor.apply()
            keys.size
        }.getOrDefault(0)
    }

    fun <T> Context.setKey(path: String, value: T) {
        runCatching { getSharedPrefs().edit().putString(path, value?.toJsonLiteral()).apply() }
    }

    fun <T> Context.setKey(folder: String, path: String, value: T) = setKey(getFolderName(folder, path), value)

    fun <T : Any> Context.getKey(path: String, valueType: Class<T>): T? =
        runCatching {
            val json = getSharedPrefs().getString(path, null) ?: return null
            AppUtils.parseJson(json, valueType.kotlin)
        }.getOrNull()

    inline fun <reified T : Any> Context.getKey(path: String, defVal: T?): T? =
        try {
            val json = getSharedPrefs().getString(path, null)
            if (json == null) defVal else AppUtils.parseJson<T>(json)
        } catch (_: Exception) {
            null
        }

    inline fun <reified T : Any> Context.getKey(path: String): T? = getKey(path, null)

    inline fun <reified T : Any> Context.getKey(folder: String, path: String): T? = getKey(getFolderName(folder, path), null)

    inline fun <reified T : Any> Context.getKey(folder: String, path: String, defVal: T?): T? =
        getKey(getFolderName(folder, path), defVal) ?: defVal
}
