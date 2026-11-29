import LocalAuthentication
import Observation
import SwiftUI
import UIKit

/// Asks for Face ID, Touch ID or the passcode to open the app, and can cover it in the app switcher.
@Observable
final class AppLock {
    static let shared = AppLock()

    private(set) var isEnabled: Bool
    private(set) var isLocked: Bool
    /// The app is leaving the screen: cover it.
    private(set) var isCovered = false
    private(set) var failure: String?
    /// Seconds in the background before it locks again.
    var delay: Int {
        didSet { defaults.set(delay, forKey: Keys.delay) }
    }
    var hidesInSwitcher: Bool {
        didSet { defaults.set(hidesInSwitcher, forKey: Keys.hides) }
    }

    private var leftAt: Date?
    private var isAsking = false
    private var window: UIWindow?
    private let defaults: UserDefaults

    private enum Keys {
        static let enabled = "nobu_app_lock"
        static let delay = "nobu_app_lock_delay"
        static let hides = "nobu_app_lock_hides"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let enabled = defaults.bool(forKey: Keys.enabled)
        isEnabled = enabled
        isLocked = enabled
        delay = defaults.integer(forKey: Keys.delay)
        hidesInSwitcher = defaults.bool(forKey: Keys.hides)
    }

    /// Shows or hides the cover: a window above sheets, the reader and the player.
    func updateWindow() {
        guard isLocked || isCovered else {
            window?.isHidden = true
            window = nil
            return
        }
        guard window == nil else { return }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState != .unattached }) else { return }
        let cover = UIWindow(windowScene: scene)
        cover.windowLevel = .alert + 1
        cover.rootViewController = UIHostingController(rootView: AppLockCover())
        cover.rootViewController?.view.backgroundColor = .clear
        cover.isHidden = false
        window = cover
    }

    /// Turns the lock on or off; either needs the person to prove it is them.
    func setEnabled(_ enabled: Bool) async {
        guard await authenticate() else { return }
        isEnabled = enabled
        isLocked = false
        defaults.set(enabled, forKey: Keys.enabled)
    }

    func unlock() async {
        guard isLocked, !isAsking else { return }
        if await authenticate() { isLocked = false }
        updateWindow()
    }

    func phaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .active:
            isCovered = false
            if isEnabled, !isLocked, let leftAt, Date().timeIntervalSince(leftAt) >= Double(delay) { isLocked = true }
            leftAt = nil
            if isLocked { Task { await unlock() } }
        case .inactive:
            // The Face ID sheet itself makes the app inactive.
            isCovered = (hidesInSwitcher || isEnabled) && !isAsking
        case .background:
            isCovered = hidesInSwitcher || isEnabled
            if leftAt == nil { leftAt = Date() }
        @unknown default:
            break
        }
        updateWindow()
    }

    private func authenticate() async -> Bool {
        isAsking = true
        defer { isAsking = false }
        let context = LAContext()
        var error: NSError?
        // With the passcode as a fallback, so nobody is locked out of their library.
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            failure = error?.localizedDescription
            // Without a passcode on the device there is nothing to check.
            return true
        }
        do {
            let passed = try await context.evaluatePolicy(
                .deviceOwnerAuthentication, localizedReason: String(localized: "Unlock Nobuyomi")
            )
            failure = nil
            return passed
        } catch {
            failure = error.localizedDescription
            return false
        }
    }
}

/// Covers the app while it is locked, or in the app switcher.
struct AppLockCover: View {
    @State private var lock = AppLock.shared

    var body: some View {
        if lock.isLocked || lock.isCovered {
            ZStack {
                Rectangle()
                    .fill(.background)
                    .ignoresSafeArea()
                if lock.isLocked {
                    VStack(spacing: 18) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 44))
                            .foregroundStyle(Color.accentColor)
                        Text("Nobuyomi is locked")
                            .font(.headline)
                        Button("Unlock") { Task { await lock.unlock() } }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .task { await lock.unlock() }
        }
    }
}
