package nobuyomi.host.cloudstream

import kotlinx.coroutines.InternalCoroutinesApi
import kotlinx.coroutines.MainCoroutineDispatcher
import kotlinx.coroutines.internal.MainDispatcherFactory
import java.util.concurrent.Executors
import kotlin.coroutines.CoroutineContext

/**
 * `Dispatchers.Main` for the host. On Android it is the app's UI thread; CloudStream's library and
 * its plugins switch to it for small jobs (`mainWork`, Rhino contexts). Here it is one thread of its
 * own, so that work runs in order, off the threads making requests. Found through
 * META-INF/services, as kotlinx.coroutines finds Android's.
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
