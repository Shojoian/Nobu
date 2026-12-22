import SwiftUI
import WidgetKit

/// Kura's widget extension. It holds only the downloads Live Activity, so Kura offers no Home Screen
/// widget.
@main
struct KuraWidgets: WidgetBundle {
    var body: some Widget {
        DownloadLiveActivity()
    }
}
