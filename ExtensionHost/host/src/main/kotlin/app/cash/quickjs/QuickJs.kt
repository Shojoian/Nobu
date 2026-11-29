package app.cash.quickjs

import org.mozilla.javascript.ConsString
import org.mozilla.javascript.Context
import org.mozilla.javascript.NativeArray
import org.mozilla.javascript.Scriptable
import org.mozilla.javascript.ScriptableObject
import org.mozilla.javascript.Undefined
import java.io.Closeable

/**
 * QuickJS's Java API (app.cash.quickjs), which extensions use to run a site's JavaScript (unpacking
 * players, decoding links), on Mozilla Rhino. Suwayomi's version runs on GraalJS, which isn't in the
 * iOS runtime; Rhino is plain Java and runs interpreted, so it works on the iOS JVM too. The host's
 * JAR comes first on the class path, so this class replaces AndroidCompat's.
 */
class QuickJs private constructor() : Closeable {
    private var scope: ScriptableObject?

    init {
        scope = withRhino { it.initStandardObjects() }
    }

    fun evaluate(script: String): Any? = evaluate(script, "script.js")

    fun evaluate(script: String, fileName: String): Any? {
        val scope = scope ?: throw IllegalStateException("QuickJs is closed")
        return try {
            withRhino { context -> translate(context.evaluateString(scope, script, fileName, 1, null)) }
        } catch (e: Exception) {
            throw QuickJsException(e.message ?: e.toString(), e)
        }
    }

    /** QuickJS compiles to bytecode; here the "bytecode" is the source, run again by [execute]. */
    fun compile(sourceCode: String, fileName: String): ByteArray = sourceCode.toByteArray()

    fun execute(bytecode: ByteArray): Any? = evaluate(String(bytecode))

    fun <T> set(name: String, type: Class<T>, value: T) {
        val scope = scope ?: throw IllegalStateException("QuickJs is closed")
        withRhino { ScriptableObject.putProperty(scope, name, Context.javaToJS(value, scope)) }
    }

    override fun close() {
        scope = null
    }

    /** Results as QuickJS gives them: strings, booleans, Integer or Double, and arrays of those. */
    private fun translate(value: Any?): Any? =
        when (value) {
            null, is Undefined -> null
            is ConsString -> value.toString()
            is CharSequence -> value.toString()
            is Boolean -> value
            is Number -> number(value)
            is NativeArray -> array(value)
            is Scriptable -> Context.jsToJava(value, Any::class.java)
            else -> value
        }

    private fun number(value: Number): Any {
        val double = value.toDouble()
        return if (double % 1.0 == 0.0 && double >= Int.MIN_VALUE && double <= Int.MAX_VALUE) double.toInt() else double
    }

    private fun array(value: NativeArray): Any {
        val items = (0 until value.length.toInt()).map { translate(value[it]) }
        return when {
            items.isEmpty() -> emptyArray<Any?>()
            items.all { it is String } -> items.map { it as String }.toTypedArray()
            items.all { it is Boolean } -> items.map { it as Boolean }.toBooleanArray()
            items.all { it is Int } -> items.map { it as Int }.toIntArray()
            items.all { it is Number } -> items.map { (it as Number).toDouble() }.toDoubleArray()
            else -> items.toTypedArray()
        }
    }

    companion object {
        @JvmStatic
        fun create(): QuickJs = QuickJs()
    }
}

/** Rhino ties a context to a thread; extensions call from coroutines, so each call enters its own. */
private inline fun <R> withRhino(block: (Context) -> R): R {
    val context = Context.enter()
    try {
        // Interpreted: the iOS JVM can't run classes Rhino would generate as fast as it interprets.
        @Suppress("DEPRECATION")
        context.optimizationLevel = -1
        context.languageVersion = Context.VERSION_ECMASCRIPT
        return block(context)
    } finally {
        Context.exit()
    }
}
