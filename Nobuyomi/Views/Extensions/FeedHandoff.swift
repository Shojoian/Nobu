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

    static func forget(_ source: ExtensionSource, _ entry: ExtensionEntry) {
        let names = UserDefaults.standard.stringArray(forKey: key) ?? []
        UserDefaults.standard.set(names.filter { $0 != name(source, entry) }, forKey: key)
    }

    /// Whether a video this size is upright enough for the feed.
    nonisolated static func isVertical(_ size: CGSize) -> Bool {
        size.width > 0 && size.height > size.width * 1.2
    }

    /// Whether a video this size is wide (such as 16:9), for the full player.
    nonisolated static func isWide(_ size: CGSize) -> Bool {
        size.height > 0 && size.width > size.height * 1.2
    }
}

extension View {
    /// Calls `perform` with the size of the video `player` plays, once it's known. It's checked as the
    /// video starts, for up to 20 seconds.
    func watchVideoShape(of player: AVPlayer?, isOn: Bool, perform: @escaping (CGSize) -> Void) -> some View {
        task(id: player.map(ObjectIdentifier.init)) { @MainActor in
            guard isOn, let player else { return }
            for _ in 0..<40 {
                let size = player.currentItem?.presentationSize ?? .zero
                if size.width > 0, size.height > 0 {
                    perform(size)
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
