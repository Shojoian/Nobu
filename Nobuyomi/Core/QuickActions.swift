import SwiftUI
import UIKit

/// The actions in the menu that opens when the person holds Kura's Home Screen icon: each one
/// opens a tab. A pick that starts the app waits here until the tabs are on screen.
@MainActor
@Observable
final class QuickActions {
    static let shared = QuickActions()

    /// The tab a quick action asked for, until the tabs open it.
    var pending: AppRootTab?

    static let typePrefix = "Na.Shojoian.Nobu.open."

    static func tab(for type: String) -> AppRootTab? {
        switch type.replacingOccurrences(of: typePrefix, with: "") {
        case "updates": .updates
        case "browse": .browse
        case "global": .discover
        case "history": .search
        case "library": .library
        default: nil
        }
    }

    private static var items: [UIApplicationShortcutItem] {
        [
            item("updates", String(localized: "Updates"), "bell"),
            item("browse", String(localized: "Browse"), "safari"),
            item("global", String(localized: "Search All Extensions"), "globe"),
            item("history", String(localized: "History"), "clock.arrow.circlepath")
        ]
    }

    private static func item(_ name: String, _ title: String, _ symbol: String) -> UIApplicationShortcutItem {
        UIApplicationShortcutItem(type: typePrefix + name, localizedTitle: title, localizedSubtitle: nil,
                                  icon: UIApplicationShortcutIcon(systemImageName: symbol))
    }

    /// Puts the actions on the Home Screen icon.
    func install() {
        UIApplication.shared.shortcutItems = Self.items
    }

    @discardableResult
    func handle(_ item: UIApplicationShortcutItem) -> Bool {
        guard let tab = Self.tab(for: item.type) else { return false }
        pending = tab
        return true
    }
}

/// Hands quick actions to QuickActions: one that started the app, and one picked while it runs.
final class QuickActionSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let item = connectionOptions.shortcutItem { QuickActions.shared.handle(item) }
    }

    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        completionHandler(QuickActions.shared.handle(shortcutItem))
    }
}
