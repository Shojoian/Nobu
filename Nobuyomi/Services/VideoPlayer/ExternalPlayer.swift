import SourceKit
import SwiftUI
import UIKit

/// Other players an episode's stream can be opened in, through their URL schemes. They get the
/// stream's address only, not the extension's headers, so streams that need a referer or a cookie
/// may not play there.
nonisolated enum ExternalPlayer: String, CaseIterable, Identifiable, Sendable {
    case vlc
    case infuse
    case outplayer
    case nPlayer
    case senPlayer

    var id: String { rawValue }

    var name: String {
        switch self {
        case .vlc: "VLC"
        case .infuse: "Infuse"
        case .outplayer: "Outplayer"
        case .nPlayer: "nPlayer"
        case .senPlayer: "SenPlayer"
        }
    }

    /// The address that opens `stream` in this player.
    func url(for stream: URL) -> URL? {
        let address = stream.absoluteString
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        guard let encoded = address.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        return switch self {
        case .vlc: URL(string: "vlc-x-callback://x-callback-url/stream?url=\(encoded)")
        case .infuse: URL(string: "infuse://x-callback-url/play?url=\(encoded)")
        case .outplayer: URL(string: "outplayer://\(address)")
        case .nPlayer: URL(string: "nplayer-\(address)")
        case .senPlayer: URL(string: "SenPlayer://x-callback-url/play?url=\(encoded)")
        }
    }
}

/// The player menu's items for opening the stream in another player, or copying its address.
struct ExternalPlayerMenu: View {
    let video: Anime.Video
    let pause: @MainActor () -> Void
    /// Called with a player that isn't installed.
    let notInstalled: @MainActor (ExternalPlayer) -> Void

    var body: some View {
        if let stream = URL(string: video.url), let scheme = stream.scheme?.lowercased(), scheme == "http" || scheme == "https" {
            Menu {
                ForEach(ExternalPlayer.allCases) { player in
                    Button(player.name) { open(stream, in: player) }
                }
                Divider()
                Button {
                    UIPasteboard.general.url = stream
                } label: {
                    Label("Copy Stream Address", systemImage: "doc.on.doc")
                }
            } label: {
                Label("Open in Another Player", systemImage: "arrow.up.forward.app")
            }
        }
    }

    private func open(_ stream: URL, in player: ExternalPlayer) {
        guard let target = player.url(for: stream) else { return }
        pause()
        Task {
            let opened = await UIApplication.shared.open(target)
            if !opened { notInstalled(player) }
        }
    }
}
