// Stand-ins for the AndroidX fragment classes CloudStream plugins name in their own settings screens
// (a plugin checks whether its context is an activity, and shows a bottom sheet from it). Kura never
// shows those screens and never makes these: a plugin that checks finds its context isn't an
// activity, as on a CloudStream build without one. They only let such plugins load.
package androidx.fragment.app

open class FragmentManager

open class FragmentActivity : android.app.Activity() {
    open val supportFragmentManager: FragmentManager
        get() = throw UnsupportedOperationException("Kura can't show a CloudStream plugin's own screens.")
}

open class Fragment

open class DialogFragment : Fragment() {
    open fun show(manager: FragmentManager, tag: String?): Unit =
        throw UnsupportedOperationException("Kura can't show a CloudStream plugin's own screens.")

    open fun dismiss() = Unit
}
