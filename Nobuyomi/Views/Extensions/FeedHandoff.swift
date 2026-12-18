import AVFoundation
import SwiftUI

/// Titles whose videos turned out to be vertical (9:16), such as short dramas: watching one opens the
/// swipe feed instead of the full player.
enum VerticalTitles {
    private static let key = "nobu_vertical_titles"

    private static func name(_ source: ExtensionSource, _ entry: ExtensionEntry) -> String {
        source.id + "\u{1}" + entry.url
    }

    static func contains(_ source: ExtensionSource, _ entry: ExtensionEntry) -> Bool {
        (UserDefaults.standard.stringArray(forKey: key) ?? []).contains(name(source, entry))
    }

    static func remember(_ source: ExtensionSource, _ entry: ExtensionEntry) {
        var names = UserDefaults.standard.stringArray(forKey: key) ?? []
        guard !names.contains(name(source, entry)) else { return }
        // The newest few hundred are plenty.
        names = Array((names + [name(source, entry)]).suffix(500))
        UserDefaults.standard.set(names, forKey: key)
    }

    /// Whether a video this size is upright enough for the feed.
    nonisolated static func isVertical(_ size: CGSize) -> Bool {
        size.width > 0 && size.height > size.width * 1.2
    }
}

extension View {
    /// Calls `perform` once the video in `surface` turns out to be vertical. It's checked as the video
    /// starts, for up to 20 seconds.
    func watchForVerticalVideo(_ surface: AVPlayerVideoPlaybackSurface?, isOn: Bool, perform: @escaping () -> Void) -> some View {
        task(id: surface.map(ObjectIdentifier.init)) {
            guard isOn, let player = surface?.player else { return }
            for _ in 0..<40 {
                let size = player.currentItem?.presentationSize ?? .zero
                if size.width > 0 {
                    if VerticalTitles.isVertical(size) { perform() }
                    return
                }
                try? await Task.sleep(for: .milliseconds(500))
                if Task.isCancelled { return }
            }
        }
    }
}

/// Other installed extensions that have the title.
struct OtherExtensionsSheet: View {
    let title: String
    let kind: ExtensionKind
    let readerFactory: MediaDetailReaderViewFactory?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                ExtensionAvailabilitySection(titles: [title], kind: kind, readerFactory: readerFactory)
                    .padding(.vertical, 16)
            }
            .navigationTitle("Other Extensions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
