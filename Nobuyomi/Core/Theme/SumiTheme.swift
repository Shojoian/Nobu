import SwiftUI
import UIKit

// Sumi, the app's look: warm paper and soft ink, with one seal red kept for the main action and for
// what is unread. Every color has a light and a dark value in the asset catalog (Assets/Sumi).

extension Color {
    /// The page behind everything: warm paper, or night.
    static let sumiPaper = Color("SumiPaper")
    /// Cards, rows and fields that sit on the paper.
    static let sumiSurface = Color("SumiSurface")
    /// Fills one step up: tiles, segmented controls, empty bars.
    static let sumiRaised = Color("SumiRaised")
    /// Hairlines between rows and around cards.
    static let sumiLine = Color("SumiLine")
    /// Text and icons.
    static let sumiInk = Color("SumiInk")
    /// Second-level text: dates, counts, captions.
    static let sumiInkSoft = Color("SumiInkSoft")
    /// The seal: the main action and unread marks.
    static let sumiSeal = Color("SumiSeal")
    static let sumiOnSeal = Color("SumiOnSeal")
    /// Anime and novels, where a kind needs its own color.
    static let sumiIndigo = Color("SumiIndigo")
    static let sumiPine = Color("SumiPine")
    /// The floating tab capsule and what is drawn on it.
    static let sumiBar = Color("SumiBar")
    static let sumiOnBar = Color("SumiOnBar")
}

/// Sumi's two typefaces: Space Grotesk for titles, Inter for the interface. Both follow Dynamic Type.
enum SumiFont {
    static func display(_ size: CGFloat, relativeTo style: Font.TextStyle = .largeTitle) -> Font {
        .custom("SpaceGrotesk-Bold", size: size, relativeTo: style)
    }

    static func displayMedium(_ size: CGFloat, relativeTo style: Font.TextStyle = .title3) -> Font {
        .custom("SpaceGrotesk-Medium", size: size, relativeTo: style)
    }

    static func text(_ size: CGFloat, weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        let name = switch weight {
        case .bold, .heavy, .black: "Inter-Bold"
        case .semibold: "Inter-SemiBold"
        case .medium: "Inter-Medium"
        default: "Inter-Regular"
        }
        return .custom(name, size: size, relativeTo: style)
    }

    /// A screen's title, as at the top of each tab.
    static let screenTitle = display(34)
    /// A title on its own page, such as a series.
    static let title = display(22, relativeTo: .title2)
    /// A section's title.
    static let section = display(19, relativeTo: .title3)
    static let body = text(15, relativeTo: .body)
    static let row = text(17, relativeTo: .body)
    static let rowStrong = text(16, weight: .semibold, relativeTo: .body)
    static let caption = text(13, relativeTo: .footnote)
    static let label = text(12, weight: .semibold, relativeTo: .caption)
    static let button = text(15, weight: .semibold, relativeTo: .body)

    /// UIKit's navigation bars use the same titles as the SwiftUI headers.
    @MainActor
    static func applyToNavigationBars() {
        let ink = UIColor(named: "SumiInk") ?? .label
        let paper = UIColor(named: "SumiPaper") ?? .systemBackground
        let large = UIFont(name: "SpaceGrotesk-Bold", size: 34).map { UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: $0) }
        let inline = UIFont(name: "SpaceGrotesk-Bold", size: 17).map { UIFontMetrics(forTextStyle: .headline).scaledFont(for: $0) }
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.backgroundColor = paper
        if let large { appearance.largeTitleTextAttributes = [.font: large, .foregroundColor: ink] }
        if let inline { appearance.titleTextAttributes = [.font: inline, .foregroundColor: ink] }
        let scrolled = UINavigationBarAppearance()
        scrolled.configureWithDefaultBackground()
        if let large { scrolled.largeTitleTextAttributes = [.font: large, .foregroundColor: ink] }
        if let inline { scrolled.titleTextAttributes = [.font: inline, .foregroundColor: ink] }
        let bar = UINavigationBar.appearance()
        bar.standardAppearance = scrolled
        bar.compactAppearance = scrolled
        bar.scrollEdgeAppearance = appearance
    }
}

/// Sumi's own glyphs. Each is a custom symbol named `nobu.<name>`, drawn on a 24-point grid with a 1.8 stroke.
nonisolated enum NobuGlyph {
    /// The Sumi glyph that stands in for a system symbol, or nil where Sumi has none and the
    /// symbol is kept.
    static func name(for systemName: String) -> String? {
        if let exact = map[systemName] { return exact }
        // Variants such as `.circle`, `.fill` and `.circle.fill` share their base's glyph. A slashed
        // symbol (off, removed) keeps the system's, as Sumi has no slashed glyphs.
        if systemName.contains(".slash") || exceptions.contains(systemName) { return nil }
        var base = systemName
        for suffix in [".fill", ".circle", ".square"] where base.hasSuffix(suffix) {
            base.removeLast(suffix.count)
            if let found = map[base] { return found }
        }
        return nil
    }

    /// Symbols that mark a choice as on or off in pairs (a filled circle next to an empty one), so
    /// they stay the system's to keep both halves alike.
    static let exceptions: Set<String> = ["checkmark.circle", "checkmark.circle.fill", "circle", "largecircle.fill.circle"]

    /// The system symbols the app uses, matched to Sumi's glyphs.
    static let map: [String: String] = [
        "books.vertical": "library", "books.vertical.fill": "library",
        "bell": "bell", "bell.fill": "bell", "bell.badge": "updates",
        "safari": "browse", "safari.fill": "browse",
        "clock.arrow.circlepath": "history", "clock": "history",
        "ellipsis.circle": "dots", "ellipsis": "dots",
        "flame": "trending", "flame.fill": "trending", "sparkles.tv": "tv",
        "magnifyingglass": "search", "text.magnifyingglass": "search", "magnifyingglass.circle.fill": "search",
        "line.3.horizontal.decrease": "filter", "line.3.horizontal.decrease.circle": "filter",
        "arrow.up.arrow.down": "sort", "arrow.up.and.down": "sort",
        "plus": "plus", "plus.circle": "plus", "plus.circle.fill": "plus",
        "checkmark": "check",
        "xmark": "close", "xmark.circle.fill": "close",
        "chevron.left": "back", "chevron.backward": "back", "chevron.right": "chev",
        "arrow.down.circle": "download", "arrow.down.circle.fill": "download", "arrow.down.to.line": "download",
        "arrow.down.to.line.compact": "download", "square.and.arrow.down": "download", "arrow.down": "download",
        "play.fill": "play", "play.circle.fill": "play", "play": "play",
        "pause.fill": "pause", "pause.circle": "pause", "pause.circle.fill": "pause",
        "bookmark": "bookmark", "bookmark.fill": "bookmark-fill",
        "heart": "heart", "heart.fill": "heart-fill", "heart.circle.fill": "heart-fill",
        "star": "star", "star.fill": "star-fill",
        "square.and.arrow.up": "share",
        "text.bubble": "comment", "bubble.left.and.bubble.right.fill": "comment", "captions.bubble": "cc",
        "captions.bubble.fill": "cc", "character.bubble.fill": "cc",
        "arrow.triangle.2.circlepath": "track", "arrow.triangle.swap": "track",
        "square.grid.2x2": "grid", "square.grid.3x3": "grid", "list.bullet": "list",
        "trash": "trash", "arrow.clockwise": "refresh", "arrow.clockwise.circle": "refresh",
        "arrow.counterclockwise": "refresh", "exclamationmark.arrow.circlepath": "refresh",
        "globe": "globe", "globe.badge.chevron.backward": "globe",
        "lock": "lock", "lock.fill": "lock", "lock.open.fill": "lock",
        "sun.max": "sun", "sun.max.fill": "sun", "sun.min.fill": "sun", "circle.lefthalf.filled": "sun",
        "moon.stars.fill": "moon", "moon.zzz": "moon",
        "textformat": "textsize", "textformat.size": "textsize",
        "chart.bar": "chart", "chart.bar.fill": "chart",
        "checkmark.shield": "shield", "hand.raised.fill": "shield",
        "wifi": "wifi", "wifi.exclamationmark": "wifi",
        "internaldrive.fill": "storage", "externaldrive.badge.exclamationmark": "storage", "archivebox.fill": "storage",
        "puzzlepiece.extension": "extension", "puzzlepiece.extension.fill": "extension",
        "shippingbox": "repo", "server.rack": "repo",
        "eye": "eye",
        "book": "book", "book.fill": "book", "book.closed": "book", "text.book.closed": "book",
        "calendar": "calendar", "folder": "folder", "folder.badge.plus": "folder",
        "link": "link", "link.badge.plus": "link",
        "exclamationmark.triangle": "warning", "exclamationmark.triangle.fill": "warning", "ladybug.fill": "warning",
        "dice": "random", "gauge.with.dots.needle.67percent": "speed",
        "gearshape": "more", "gearshape.fill": "more", "gear": "more", "slider.horizontal.3": "more",
        "person.crop.circle.fill": "user", "person.2": "user",
        "forward.fill": "skip", "goforward.10": "skip", "gobackward.10": "rewind",
        "pip.enter": "pip", "arrow.up.left.and.arrow.down.right": "expand",
        "rectangle.stack.fill": "pages", "square.stack": "pages", "square.stack.3d.up": "pages",
        "list.bullet.rectangle": "episodes", "rectangle.portrait.and.arrow.right": "feed",
        "icloud": "cloud", "icloud.fill": "cloud", "photo.on.rectangle": "manga", "photo.on.rectangle.angled": "manga"
    ]
}

/// A Sumi glyph at a size, tinted by the foreground style. Falls back to the system symbol where
/// Sumi has no glyph for it, so every call site can pass the name it used before.
struct NobuSymbol: View {
    let systemName: String
    var size: CGFloat = 22

    @ScaledMetric private var scale: CGFloat = 1

    var body: some View {
        // A Sumi glyph fills 88% of its point size, as tall as a system symbol of the same size.
        Image(sumi: systemName)
            .font(.system(size: size * scale / 0.88))
            .frame(width: size * scale, height: size * scale)
            .accessibilityHidden(true)
    }
}

extension Image {
    /// Sumi's glyph for a system symbol name (a custom symbol, so it follows the font like the
    /// system's own), or the system symbol where Sumi has none.
    nonisolated init(sumi systemName: String) {
        if let glyph = NobuGlyph.name(for: systemName) {
            self.init("nobu." + glyph)
        } else {
            self.init(systemName: systemName)
        }
    }
}

extension Label where Title == Text, Icon == Image {
    /// `Label(_:systemImage:)` with Sumi's glyph in place of the system symbol.
    init(_ titleKey: LocalizedStringKey, sumi systemName: String) {
        self.init { Text(titleKey) } icon: { Image(sumi: systemName) }
    }

    @_disfavoredOverload
    init<S: StringProtocol>(_ title: S, sumi systemName: String) {
        self.init { Text(title) } icon: { Image(sumi: systemName) }
    }
}

extension Button where Label == SwiftUI.Label<Text, Image> {
    /// `Button(_:systemImage:role:action:)` with Sumi's glyph.
    init(_ titleKey: LocalizedStringKey, sumi systemName: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(role: role, action: action) { SwiftUI.Label(titleKey, sumi: systemName) }
    }

    @_disfavoredOverload
    init<S: StringProtocol>(_ title: S, sumi systemName: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(role: role, action: action) { SwiftUI.Label(title, sumi: systemName) }
    }
}

extension View {
    /// A card on the paper: the surface color with a hairline edge.
    func sumiCard(cornerRadius: CGFloat = 20) -> some View {
        background(Color.sumiSurface, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).stroke(Color.sumiLine, lineWidth: 1))
    }
}
