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
    /// Tapping the left or right side turns the page, in the paged modes.
    var tapTurnsPages: Bool { didSet { defaults.set(tapTurnsPages, forKey: Keys.tap) } }
    var keepsScreenOn: Bool { didSet { defaults.set(keepsScreenOn, forKey: Keys.awake) } }
    var showsPageNumber: Bool { didSet { defaults.set(showsPageNumber, forKey: Keys.pageNumber) } }
    var colorFilter: ColorFilter { didSet { defaults.set(colorFilter.rawValue, forKey: Keys.filter) } }
    /// 0 is the screen's own brightness.
    var dimming: Double { didSet { defaults.set(dimming, forKey: Keys.dimming) } }
    /// 0 is no warm tint.
    var warmth: Double { didSet { defaults.set(warmth, forKey: Keys.warmth) } }

    /// Keeps the screen from going dark while a reader is open, if the person wants that.
    func holdScreen(_ isReading: Bool) {
        UIApplication.shared.isIdleTimerDisabled = isReading && keepsScreenOn
    }

    private let defaults: UserDefaults

    private enum Keys {
        static let double = "nobu_reader_double_pages"
        static let tap = "nobu_reader_tap_turns"
        static let awake = "nobu_reader_keeps_screen_on"
        static let pageNumber = "nobu_reader_page_number"
        static let filter = "nobu_reader_color_filter"
        static let dimming = "nobu_reader_dimming"
        static let warmth = "nobu_reader_warmth"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        cropsBorders = defaults.bool(forKey: ReaderImageProcessing.cropKey)
        doublePages = defaults.bool(forKey: Keys.double)
        tapTurnsPages = defaults.object(forKey: Keys.tap) as? Bool ?? false
        keepsScreenOn = defaults.object(forKey: Keys.awake) as? Bool ?? true
        showsPageNumber = defaults.bool(forKey: Keys.pageNumber)
        colorFilter = defaults.string(forKey: Keys.filter).flatMap(ColorFilter.init(rawValue:)) ?? .none
        dimming = defaults.double(forKey: Keys.dimming)
        warmth = defaults.double(forKey: Keys.warmth)
    }
}

/// What happens to a page's image between download and display.
nonisolated enum ReaderImageProcessing {
    static let cropKey = "nobu_reader_crops_borders"

    static var processors: [any ImageProcessing] {
        guard UserDefaults.standard.bool(forKey: cropKey) else { return [] }
        return [ImageProcessors.Anonymous(id: "nobu.reader.crop.1") { image in cropped(image) }]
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
            Toggle("Tap Sides to Turn Pages", isOn: $preferences.tapTurnsPages)
            Toggle("Keep Screen On", isOn: $preferences.keepsScreenOn)
            Toggle("Always Show Page Number", isOn: $preferences.showsPageNumber)
        } header: {
            Text("Pages")
        } footer: {
            Text("Two pages and tapping the sides work in the right to left and left to right modes. Cropping applies to pages loaded after you change it.")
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

/// Handles a tap at a fraction of a page's width; returns whether it did.
private nonisolated struct ReaderTapZoneKey: EnvironmentKey {
    nonisolated(unsafe) static let defaultValue: ((CGFloat) -> Bool)? = nil
}

extension EnvironmentValues {
    var readerTapZone: ((CGFloat) -> Bool)? {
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
