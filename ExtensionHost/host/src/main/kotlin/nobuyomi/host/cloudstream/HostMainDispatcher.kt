package nobuyomi.host.cloudstream

import kotlinx.coroutines.InternalCoroutinesApi
import kotlinx.coroutines.MainCoroutineDispatcher
import kotlinx.coroutines.internal.MainDispatcherFactory
import java.util.concurrent.Executors
import kotlin.coroutines.CoroutineContext

/**
 * A `Dispatchers.Main` for the host when no other is on the class path. On Android it is the app's
 * UI thread; CloudStream's library and its plugins switch to it for small jobs (`mainWork`, Rhino
 * contexts). Where the class path has one for the emulated Android main looper (as the iOS build
 * does), kotlinx.coroutines prefers that one; otherwise this one runs the work on a thread of its
 * own. Found through META-INF/services, as kotlinx.coroutines finds Android's.
 */
@OptIn(InternalCoroutinesApi::class)
class HostMainDispatcherFactory : MainDispatcherFactory {
    override val loadPriority: Int = 0

    override fun createDispatcher(allFactories: List<MainDispatcherFactory>): MainCoroutineDispatcher = HostMainDispatcher
}

object HostMainDispatcher : MainCoroutineDispatcher() {
    @Volatile
    private var thread: Thread? = null

    private val executor = Executors.newSingleThreadExecutor { work ->
        Thread(work, "Kura main").also {
            it.isDaemon = true
            thread = it
        }
    }

    override val immediate: MainCoroutineDispatcher get() = Immediate

    override fun dispatch(context: CoroutineContext, block: Runnable) = executor.execute(block)

    override fun toString() = "Dispatchers.Main (host)"

    private object Immediate : MainCoroutineDispatcher() {
        override val immediate: MainCoroutineDispatcher get() = this

        override fun isDispatchNeeded(context: CoroutineContext) = Thread.currentThread() !== thread

        override fun dispatch(context: CoroutineContext, block: Runnable) = HostMainDispatcher.dispatch(context, block)

        override fun toString() = "Dispatchers.Main.immediate (host)"
    }
}
