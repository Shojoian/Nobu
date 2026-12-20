import UIKit

/// Answers iOS when it asks which orientations the app allows right now.
final class OrientationDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        OrientationLock.mask
    }

    /// The scene's delegate takes the Home Screen icon's quick actions (QuickActions).
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = QuickActionSceneDelegate.self
        return configuration
    }
}

/// Holds the app in one orientation while an episode plays.
enum OrientationLock {
    private(set) static var mask: UIInterfaceOrientationMask = standard
    private static var pendingRelease: Task<Void, Never>?

    private static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private static var standard: UIInterfaceOrientationMask { isPad ? .all : .allButUpsideDown }

    static func lockLandscape() {
        pendingRelease?.cancel()
        apply(.landscape, turningTo: .landscapeRight)
    }

    /// Turns the player the other way: to landscape, or back to portrait.
    static func toggle() {
        pendingRelease?.cancel()
        if scene?.interfaceOrientation.isLandscape == true {
            apply(mask == .landscape ? .portrait : mask, turningTo: .portrait)
        } else {
            apply(mask == .portrait ? .landscape : mask, turningTo: .landscapeRight)
        }
    }

    /// Lets the app rotate freely again. It waits a moment, so going straight to the next episode
    /// doesn't turn the screen back and forth.
    static func release() {
        pendingRelease?.cancel()
        pendingRelease = Task {
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            apply(standard, turningTo: isPad ? nil : .portrait)
        }
    }

    private static var scene: UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    }

    private static func apply(_ newMask: UIInterfaceOrientationMask, turningTo target: UIInterfaceOrientationMask?) {
        mask = newMask
        guard let scene else { return }
        for window in scene.windows {
            var controller = window.rootViewController
            while let current = controller {
                current.setNeedsUpdateOfSupportedInterfaceOrientations()
                controller = current.presentedViewController
            }
        }
        if let target {
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: target)) { @Sendable _ in }
        }
    }
}
