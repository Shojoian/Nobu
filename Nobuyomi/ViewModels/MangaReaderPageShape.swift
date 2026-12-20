import CoreGraphics
import Foundation
import SourceKit

/// Long-strip detection, as Mihon forks have it: a series with no reading mode of its own, whose first
/// pages are much taller than wide, switches to Webtoon while the reader is still on its first pages.
/// The switch isn't saved, so the series is looked at again the next time it opens.
extension MangaReaderViewModel {
    /// How much taller than wide a page is, at least, to count as part of a long strip.
    nonisolated static let longStripRatio: CGFloat = 2.5
    /// Pages looked at before deciding.
    nonisolated static let pageShapesNeeded = 3

    /// Whether these height-to-width ratios are a long strip: more than half of them at least `longStripRatio`.
    nonisolated static func isLongStrip(_ ratios: [CGFloat]) -> Bool {
        guard ratios.count >= pageShapesNeeded else { return false }
        return ratios.filter { $0 >= longStripRatio }.count * 2 > ratios.count
    }

    /// Whether the reader may still change the mode by itself: nothing chose one, and it isn't a strip already.
    var mayDetectLongStrip: Bool {
        guard PlaybackPreferences.shared.detectsLongStrips, overrideViewer == .Default else { return false }
        if let viewer = entry.manga?.viewer, viewer != .Default { return false }
        return activeViewer != .Webtoon && activeViewer != .Vertical
    }

    func notePageShape(_ size: CGSize) {
        guard isActive, !pageShapeDecided, size.width > 0, size.height > 0 else { return }
        guard mayDetectLongStrip else {
            pageShapeDecided = true
            return
        }
        pageShapes.append(size.height / size.width)
        guard pageShapes.count >= Self.pageShapesNeeded else { return }
        pageShapeDecided = true
        // Past the first pages the switch would move the reader under the user's finger.
        guard Self.isLongStrip(pageShapes), pagedIndex < Self.pageShapesNeeded else { return }
        setViewerOverride(.Webtoon, saves: false)
    }
}
