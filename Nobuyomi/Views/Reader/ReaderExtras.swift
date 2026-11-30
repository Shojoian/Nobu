import SwiftUI
import UIKit

// MARK: - Tapping

/// Where taps turn pages.
nonisolated enum ReaderTapLayout: String, CaseIterable, Sendable {
    case off
    case sides
    case lShape
    case kindle
    case edges

    var title: LocalizedStringKey {
        switch self {
        case .off: "Off"
        case .sides: "Sides"
        case .lShape: "L-Shape"
        case .kindle: "Below the Top"
        case .edges: "Both Edges Forward"
        }
    }

    nonisolated enum Action: Sendable {
        case menu
        case forward
        case back
    }

    /// What a tap does, at fractions of the page's width and height.
    func action(at point: CGPoint, isRightToLeft: Bool) -> Action {
        let (x, y) = (point.x, point.y)
        switch self {
        case .off:
            return .menu
        case .sides:
            if x < 0.3 { return isRightToLeft ? .forward : .back }
            if x > 0.7 { return isRightToLeft ? .back : .forward }
            return .menu
        case .lShape:
            if y < 0.3 { return .back }
            if y > 0.7 { return .forward }
            if x < 0.3 { return .back }
            return x > 0.7 ? .forward : .menu
        case .kindle:
            if y < 0.25 { return .menu }
            return x < 0.33 ? .back : .forward
        case .edges:
            if x < 0.3 || x > 0.7 { return .forward }
            return y > 0.7 ? .back : .menu
        }
    }
}

// MARK: - Auto-scroll

/// Scrolls a webtoon by itself, and waits while a finger is on it.
final class ReaderAutoScroller: NSObject {
    private weak var scrollView: UIScrollView?
    private var link: CADisplayLink?
    private var rest: CGFloat = 0
    private var last: CFTimeInterval = 0
    /// Called as it scrolls, to load what comes next.
    var onScroll: (() -> Void)?

    /// Points a second; 0 stops.
    private(set) var speed: CGFloat = 0

    var isRunning: Bool { link != nil }

    func set(_ newSpeed: CGFloat, on view: UIScrollView) {
        scrollView = view
        speed = newSpeed
        if newSpeed > 0, link == nil {
            let made = CADisplayLink(target: self, selector: #selector(step))
            made.add(to: .main, forMode: .common)
            last = 0
            rest = 0
            link = made
        } else if newSpeed <= 0 {
            stop()
        }
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func step(_ link: CADisplayLink) {
        guard let scrollView else { return stop() }
        defer { last = link.timestamp }
        guard last > 0, !scrollView.isTracking, !scrollView.isDragging, !scrollView.isDecelerating, !scrollView.isZooming else { return }
        rest += speed * CGFloat(min(link.timestamp - last, 0.1))
        let scale = max(scrollView.window?.screen.scale ?? 2, 1)
        let move = (rest * scale).rounded(.down) / scale
        guard move > 0 else { return }
        rest -= move
        let bottom = max(0, scrollView.contentSize.height - scrollView.bounds.height)
        guard scrollView.contentOffset.y < bottom else { return }
        scrollView.contentOffset.y = min(scrollView.contentOffset.y + move, bottom)
        onScroll?()
    }
}

// MARK: - Comments

/// What the reader's Comments button shows for a chapter's key; nil where there are none.
private nonisolated struct ReaderCommentsKey: EnvironmentKey {
    nonisolated(unsafe) static let defaultValue: ((String) -> CommentsTarget?)? = nil
}

extension EnvironmentValues {
    var readerComments: ((String) -> CommentsTarget?)? {
        get { self[ReaderCommentsKey.self] }
        set { self[ReaderCommentsKey.self] = newValue }
    }
}

// MARK: - Which chapters come next

/// The chapters the reader moves through: without hidden groups, doubles and, if wanted, read ones.
enum ReaderChapterList {
    static func chapters(
        _ items: [ExtensionItem], opening item: ExtensionItem, filter: ItemFilter, isRead: (ExtensionItem) -> Bool
    ) -> [ExtensionItem] {
        let preferences = ReaderPreferences.shared
        var kept = items.filter { $0.id == item.id || filter.admitsGroup($0) }
        if preferences.skipsRead {
            kept = kept.filter { $0.id == item.id || !isRead($0) }
        }
        if preferences.skipsDuplicates {
            // One upload of each chapter: the opened one's group where it has one.
            var chosen: [Float: String] = [:]
            for candidate in kept where candidate.number >= 0 {
                if candidate.id == item.id {
                    chosen[candidate.number] = candidate.id
                } else if chosen[candidate.number] == nil {
                    chosen[candidate.number] = candidate.id
                } else if candidate.scanlator == item.scanlator, chosen[candidate.number] != item.id,
                          kept.first(where: { $0.id == chosen[candidate.number] })?.scanlator != item.scanlator {
                    chosen[candidate.number] = candidate.id
                }
            }
            kept = kept.filter { $0.number < 0 || chosen[$0.number] == $0.id }
        }
        return kept
    }
}
