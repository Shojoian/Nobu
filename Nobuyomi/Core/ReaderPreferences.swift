import Nuke
import Observation
import SwiftUI
import UIKit

/// How manga pages look and behave in the reader.
@Observable
final class ReaderPreferences {
    static let shared = ReaderPreferences()

    enum ColorFilter: String, CaseIterable {
        case none
        case grayscale
        case inverted
        case sepia

        var title: LocalizedStringKey {
            switch self {
            case .none: "None"
            case .grayscale: "Grayscale"
            case .inverted: "Inverted"
            case .sepia: "Sepia"
            }
        }
    }

    var cropsBorders: Bool { didSet { defaults.set(cropsBorders, forKey: ReaderImageProcessing.cropKey) } }
    /// Two pages side by side in landscape, in the paged modes.
    var doublePages: Bool { didSet { defaults.set(doublePages, forKey: Keys.double) } }
    /// Where taps turn pages (or, in webtoons, scroll).
    var tapLayout: ReaderTapLayout { didSet { defaults.set(tapLayout.rawValue, forKey: Keys.tapLayout) } }
    /// Wide pages turn sideways to fill the screen, in the paged modes.
    var rotatesWidePages: Bool { didSet { defaults.set(rotatesWidePages, forKey: ReaderImageProcessing.rotateKey) } }
    /// Wide pages are cut in two, one half above the other, in the long strip modes.
    var splitsWidePages: Bool { didSet { defaults.set(splitsWidePages, forKey: ReaderImageProcessing.splitKey) } }
    /// Points a second webtoons scroll by themselves.
    var autoScrollSpeed: Double { didSet { defaults.set(autoScrollSpeed, forKey: Keys.autoScroll) } }
    /// The part of the width left free on each side of a long strip.
    var sidePadding: Double { didSet { defaults.set(sidePadding, forKey: Keys.sidePadding) } }
    /// The next chapter is the next one not read yet.
    var skipsRead: Bool { didSet { defaults.set(skipsRead, forKey: Keys.skipsRead) } }
    /// Other uploads of the same chapter are passed over.
    var skipsDuplicates: Bool { didSet { defaults.set(skipsDuplicates, forKey: Keys.skipsDuplicates) } }
    var keepsScreenOn: Bool { didSet { defaults.set(keepsScreenOn, forKey: Keys.awake) } }
    /// The volume buttons turn pages while the reader is open: down forward, up back.
    var turnsWithVolumeButtons: Bool { didSet { defaults.set(turnsWithVolumeButtons, forKey: Keys.volumeButtons) } }
    var showsPageNumber: Bool { didSet { defaults.set(showsPageNumber, forKey: Keys.pageNumber) } }
    /// The reader's footer turns pages with a slider instead of the arrows.
    var usesPageSlider: Bool { didSet { defaults.set(usesPageSlider, forKey: Keys.pageSlider) } }
    var colorFilter: ColorFilter { didSet { defaults.set(colorFilter.rawValue, forKey: Keys.filter) } }
    /// 0 is the screen's own brightness.
    var dimming: Double { didSet { defaults.set(dimming, forKey: Keys.dimming) } }
    /// 0 is no warm tint.
    var warmth: Double { didSet { defaults.set(warmth, forKey: Keys.warmth) } }
    /// The color around and between pages.
    var background: ReaderBackground { didSet { defaults.set(background.rawValue, forKey: Keys.background) } }

    /// Keeps the screen from going dark while a reader is open, if the person wants that.
    func holdScreen(_ isReading: Bool) {
        UIApplication.shared.isIdleTimerDisabled = isReading && keepsScreenOn
    }

    private let defaults: UserDefaults

    private enum Keys {
        static let double = "nobu_reader_double_pages"
        static let tap = "nobu_reader_tap_turns"
        static let tapLayout = "nobu_reader_tap_layout"
        static let autoScroll = "nobu_reader_auto_scroll_speed"
        static let sidePadding = "nobu_reader_side_padding"
        static let skipsRead = "nobu_reader_skips_read"
        static let skipsDuplicates = "nobu_reader_skips_duplicates"
        static let awake = "nobu_reader_keeps_screen_on"
        static let pageNumber = "nobu_reader_page_number"
        static let pageSlider = "nobu_reader_page_slider"
        static let filter = "nobu_reader_color_filter"
        static let dimming = "nobu_reader_dimming"
        static let warmth = "nobu_reader_warmth"
        static let background = "kura_reader_background"
        static let volumeButtons = "kura.reader.volumeButtons"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        cropsBorders = defaults.bool(forKey: ReaderImageProcessing.cropKey)
        doublePages = defaults.bool(forKey: Keys.double)
        // Before layouts there was only a switch for the sides.
        tapLayout = defaults.string(forKey: Keys.tapLayout).flatMap(ReaderTapLayout.init(rawValue:))
            ?? (defaults.bool(forKey: Keys.tap) ? .sides : .off)
        rotatesWidePages = defaults.bool(forKey: ReaderImageProcessing.rotateKey)
        splitsWidePages = defaults.bool(forKey: ReaderImageProcessing.splitKey)
        autoScrollSpeed = defaults.object(forKey: Keys.autoScroll) as? Double ?? 60
        sidePadding = defaults.double(forKey: Keys.sidePadding)
        skipsRead = defaults.bool(forKey: Keys.skipsRead)
        skipsDuplicates = defaults.bool(forKey: Keys.skipsDuplicates)
        keepsScreenOn = defaults.object(forKey: Keys.awake) as? Bool ?? true
        turnsWithVolumeButtons = defaults.bool(forKey: Keys.volumeButtons)
        showsPageNumber = defaults.bool(forKey: Keys.pageNumber)
        usesPageSlider = defaults.bool(forKey: Keys.pageSlider)
        colorFilter = defaults.string(forKey: Keys.filter).flatMap(ColorFilter.init(rawValue:)) ?? .none
        dimming = defaults.double(forKey: Keys.dimming)
        warmth = defaults.double(forKey: Keys.warmth)
        background = defaults.string(forKey: Keys.background).flatMap(ReaderBackground.init(rawValue:)) ?? .black
    }
}

/// The color around and between a reader's pages.
nonisolated enum ReaderBackground: String, CaseIterable, Sendable {
    case black
    case gray
    case white
    /// Black in Dark Mode, white in Light Mode.
    case system

    var title: LocalizedStringKey {
        switch self {
        case .black: "Black"
        case .gray: "Gray"
        case .white: "White"
        case .system: "Follow Appearance"
        }
    }

    func color(dark: Bool) -> Color { Color(uiColor(dark: dark)) }

    func uiColor(dark: Bool) -> UIColor {
        switch self {
        case .black: .black
        case .gray: UIColor(white: 0.2, alpha: 1)
        case .white: .white
        case .system: dark ? .black : .white
        }
    }

    /// A color that follows Light and Dark Mode where the background does.
    var dynamicColor: UIColor {
        UIColor { traits in uiColor(dark: traits.userInterfaceStyle == .dark) }
    }
}

/// What happens to a page's image between download and display.
nonisolated enum ReaderImageProcessing {
    static let cropKey = "nobu_reader_crops_borders"
    static let rotateKey = "nobu_reader_rotates_wide"
    static let splitKey = "nobu_reader_splits_wide"
    /// How the open reader lays pages out, kept by the reader: wide pages are handled differently in each.
    static let layoutKey = "nobu_reader_layout"

    nonisolated enum Layout: String, Sendable {
        case leftToRight
        case rightToLeft
        case strip
        case stripRightToLeft
    }

    static func setLayout(_ layout: Layout) {
        UserDefaults.standard.set(layout.rawValue, forKey: layoutKey)
    }

    static var processors: [any ImageProcessing] {
        let defaults = UserDefaults.standard
        var processors: [any ImageProcessing] = []
        if defaults.bool(forKey: cropKey) {
            processors.append(ImageProcessors.Anonymous(id: "nobu.reader.crop.1") { image in cropped(image) })
        }
        switch defaults.string(forKey: layoutKey).flatMap(Layout.init(rawValue:)) {
        case .leftToRight?, .rightToLeft?:
            if defaults.bool(forKey: rotateKey) {
                processors.append(ImageProcessors.Anonymous(id: "nobu.reader.rotate.1") { image in rotated(image) })
            }
        case .strip?:
            if defaults.bool(forKey: splitKey) {
                processors.append(ImageProcessors.Anonymous(id: "nobu.reader.split.ltr.1") { image in stacked(image, rightFirst: false) })
            }
        case .stripRightToLeft?:
            if defaults.bool(forKey: splitKey) {
                processors.append(ImageProcessors.Anonymous(id: "nobu.reader.split.rtl.1") { image in stacked(image, rightFirst: true) })
            }
        case nil:
            break
        }
        return processors
    }

    private static func isWide(_ image: UIImage) -> Bool { image.size.width > image.size.height * 1.15 }

    /// A wide page turned a quarter, so it fills an upright screen.
    static func rotated(_ image: UIImage) -> UIImage {
        guard isWide(image), let source = image.cgImage else { return image }
        return UIImage(cgImage: source, scale: image.scale, orientation: .right)
    }

    /// A wide page's halves, one above the other, in reading order.
    static func stacked(_ image: UIImage, rightFirst: Bool) -> UIImage {
        guard isWide(image), let source = image.cgImage else { return image }
        let half = source.width / 2
        let height = source.height
        guard half > 0, let left = source.cropping(to: CGRect(x: 0, y: 0, width: half, height: height)),
              let right = source.cropping(to: CGRect(x: source.width - half, y: 0, width: half, height: height)) else { return image }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: half, height: height * 2)
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            let order = rightFirst ? [right, left] : [left, right]
            for (index, part) in order.enumerated() {
                UIImage(cgImage: part).draw(in: CGRect(x: 0, y: CGFloat(index * height), width: CGFloat(half), height: CGFloat(height)))
            }
        }
    }

    /// The image without its plain white or black borders. It looks at a small copy: a row or column
    /// is border while nearly all of it matches the corner's color.
    static func cropped(_ image: UIImage) -> UIImage {
        guard let source = image.cgImage, source.width > 100, source.height > 100 else { return image }
        let scale = min(1, 400 / Double(max(source.width, source.height)))
        let width = max(Int(Double(source.width) * scale), 1)
        let height = max(Int(Double(source.height) * scale), 1)
        var pixels = [UInt8](repeating: 0, count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.interpolationQuality = .low
            context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return image }

        // Only plain white or black counts as a border.
        let corners = [pixels[0], pixels[width - 1], pixels[(height - 1) * width], pixels[height * width - 1]]
        let isWhite = corners.filter { $0 > 225 }.count >= 2
        let isBlack = corners.filter { $0 < 30 }.count >= 2
        guard isWhite || isBlack else { return image }
        func isBorder(_ value: UInt8) -> Bool { (isWhite && value > 225) || (isBlack && value < 30) }
        func rowIsBorder(_ y: Int) -> Bool {
            var other = 0
            for x in 0..<width where !isBorder(pixels[y * width + x]) { other += 1 }
            return Double(other) < Double(width) * 0.01
        }
        func columnIsBorder(_ x: Int) -> Bool {
            var other = 0
            for y in 0..<height where !isBorder(pixels[y * width + x]) { other += 1 }
            return Double(other) < Double(height) * 0.01
        }
        // Never more than a third from a side, so an almost empty page stays a page.
        var top = 0, bottom = 0, left = 0, right = 0
        while top < height / 3, rowIsBorder(top) { top += 1 }
        while bottom < height / 3, rowIsBorder(height - 1 - bottom) { bottom += 1 }
        while left < width / 3, columnIsBorder(left) { left += 1 }
        while right < width / 3, columnIsBorder(width - 1 - right) { right += 1 }
        // A margin of one sample, so nothing at the edge is cut.
        top = max(top - 1, 0)
        bottom = max(bottom - 1, 0)
        left = max(left - 1, 0)
        right = max(right - 1, 0)
        guard top + bottom + left + right > 2 else { return image }

        let x = Double(left) / Double(width) * Double(source.width)
        let y = Double(top) / Double(height) * Double(source.height)
        let rect = CGRect(
            x: x.rounded(.down),
            y: y.rounded(.down),
            width: (Double(source.width) * Double(width - left - right) / Double(width)).rounded(.down),
            height: (Double(source.height) * Double(height - top - bottom) / Double(height)).rounded(.down)
        )
        guard let cropped = source.cropping(to: rect) else { return image }
        return UIImage(cgImage: cropped, scale: image.scale, orientation: image.imageOrientation)
    }
}

/// The reader's color filter, warm tint and dimming.
struct ReaderColorModifier: ViewModifier {
    @State private var preferences = ReaderPreferences.shared

    func body(content: Content) -> some View {
        filtered(content)
            .overlay {
                Color.orange
                    .opacity(preferences.warmth * 0.35)
                    .blendMode(.multiply)
                    .allowsHitTesting(false)
                    .ignoresSafeArea()
            }
            .overlay {
                Color.black
                    .opacity(preferences.dimming * 0.85)
                    .allowsHitTesting(false)
                    .ignoresSafeArea()
            }
    }

    @ViewBuilder
    private func filtered(_ content: Content) -> some View {
        switch preferences.colorFilter {
        case .none: content
        case .grayscale: content.grayscale(1)
        case .inverted: content.colorInvert()
        case .sepia: content.grayscale(0.6).colorMultiply(Color(red: 1, green: 0.93, blue: 0.78))
        }
    }
}

/// The reader's display settings, in its own sheet and in Settings.
struct ReaderDisplaySections: View {
    @State private var preferences = ReaderPreferences.shared

    var body: some View {
        Section {
            Toggle("Crop Borders", isOn: $preferences.cropsBorders)
            Toggle("Two Pages in Landscape", isOn: $preferences.doublePages)
            Picker("Background", selection: $preferences.background) {
                ForEach(ReaderBackground.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Picker("Tap to Turn Pages", selection: $preferences.tapLayout) {
                ForEach(ReaderTapLayout.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Toggle("Rotate Wide Pages", isOn: $preferences.rotatesWidePages)
            Toggle("Keep Screen On", isOn: $preferences.keepsScreenOn)
            Toggle("Volume Buttons Turn Pages", isOn: $preferences.turnsWithVolumeButtons)
            Toggle("Always Show Page Number", isOn: $preferences.showsPageNumber)
            Toggle("Page Slider Instead of Arrows", isOn: $preferences.usesPageSlider)
        } header: {
            Text("Pages")
        } footer: {
            Text("Two pages and rotating work in the right to left and left to right modes; in webtoons taps scroll. Cropping and rotating apply to pages loaded after you change them. With Volume Buttons Turn Pages, volume down goes forward and volume up goes back, and the volume stays where it was.")
        }
        Section {
            Toggle("Split Wide Pages", isOn: $preferences.splitsWidePages)
            HStack {
                Text("Side Padding")
                Slider(value: $preferences.sidePadding, in: 0...0.25, step: 0.05)
            }
            HStack {
                Text("Auto-Scroll Speed")
                Slider(value: $preferences.autoScrollSpeed, in: 20...400, step: 10)
            }
        } header: {
            Text("Webtoon and Vertical")
        } footer: {
            Text("Auto-scroll starts from the menu at the top of the reader, and waits while you touch the screen.")
        }
        Section {
            Toggle("Skip Chapters Already Read", isOn: $preferences.skipsRead)
            Toggle("Skip Other Uploads of a Chapter", isOn: $preferences.skipsDuplicates)
        } header: {
            Text("Next Chapter")
        }
        Section {
            Picker("Color Filter", selection: $preferences.colorFilter) {
                ForEach(ReaderPreferences.ColorFilter.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            HStack {
                Text("Dim")
                Slider(value: $preferences.dimming, in: 0...1)
            }
            HStack {
                Text("Warm")
                Slider(value: $preferences.warmth, in: 0...1)
            }
        } header: {
            Text("Colors")
        }
    }
}

// MARK: - Tapping

/// Handles a tap at fractions of a page's width and height; returns whether it did.
private nonisolated struct ReaderTapZoneKey: EnvironmentKey {
    nonisolated(unsafe) static let defaultValue: ((CGPoint) -> Bool)? = nil
}

extension EnvironmentValues {
    var readerTapZone: ((CGPoint) -> Bool)? {
        get { self[ReaderTapZoneKey.self] }
        set { self[ReaderTapZoneKey.self] = newValue }
    }
}

// MARK: - Sharing

/// The system's share sheet.
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// A page image to share.
struct SharedPage: Identifiable {
    let id = UUID()
    let image: UIImage
}
