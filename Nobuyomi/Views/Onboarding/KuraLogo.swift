import SwiftUI

/// Kura's logo, drawn rather than loaded: two rings around 蔵 (kura, a storehouse), the same
/// mark as the app icon. Animated, the rings draw themselves in and the character settles into
/// the middle. Home Screen icons can't move, so this plays inside the app: on launch and on the
/// welcome and What's New screens.
struct KuraLogo: View {
    var size: CGFloat = 96
    var animated = true

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var outer: CGFloat = 0
    @State private var inner: CGFloat = 0
    @State private var mark = false

    var body: some View {
        ZStack {
            Circle()
                .trim(from: 0, to: outer)
                .stroke(outerColor, style: StrokeStyle(lineWidth: size * 0.045, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(size * 0.0225)
            Circle()
                .trim(from: 0, to: inner)
                .stroke(innerColor, style: StrokeStyle(lineWidth: size * 0.04, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(size * 0.095)
            Text(verbatim: "蔵")
                .font(.system(size: size * 0.4, weight: .heavy))
                .foregroundStyle(markColor)
                .scaleEffect(mark ? 1 : 0.6)
                .opacity(mark ? 1 : 0)
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel(Text("Kura"))
        .onAppear(perform: play)
    }

    private func play() {
        guard KuraLogo.plays(animated: animated, reduceMotion: reduceMotion) else {
            outer = 1
            inner = 1
            mark = true
            return
        }
        withAnimation(.easeOut(duration: 0.55)) { outer = 1 }
        withAnimation(.easeOut(duration: 0.5).delay(0.15)) { inner = 1 }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.62).delay(0.45)) { mark = true }
    }

    /// Whether the logo moves: not when asked to stand still, nor when Reduce Motion is on.
    nonisolated static func plays(animated: Bool, reduceMotion: Bool) -> Bool {
        animated && !reduceMotion
    }

    private var outerColor: Color { colorScheme == .dark ? Color(white: 0.92) : .black }
    private var innerColor: Color {
        colorScheme == .dark ? Color(red: 0.27, green: 0.60, blue: 0.91) : Color(red: 0.05, green: 0.42, blue: 0.73)
    }
    private var markColor: Color { Color(red: 0.49, green: 0.85, blue: 0.34) }
}

/// The logo over the first screen for a moment after launch, then out of the way.
struct LaunchLogoOverlay: ViewModifier {
    @AppStorage(LaunchLogoOverlay.settingKey) private var enabled = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showing = LaunchLogoOverlay.showsOnLaunch

    static let settingKey = "kura.launchLogoAnimation"
    /// How long the logo stays before it fades: long enough for the rings and the character.
    nonisolated static let duration: Duration = .milliseconds(1_250)
    /// Once per launch: a scene that comes back from the background doesn't play it again.
    /// UI tests start the app many times and look at it straight away, so it doesn't play for them.
    @MainActor private static var showsOnLaunch = !ProcessInfo.processInfo.arguments.contains { $0.hasPrefix("--ui-test") }

    func body(content: Content) -> some View {
        content.overlay {
            if showing && LaunchLogoOverlay.shows(enabled: enabled, reduceMotion: reduceMotion) {
                ZStack {
                    Color(uiColor: .systemBackground).ignoresSafeArea()
                    KuraLogo(size: 132)
                }
                .transition(.opacity)
                .task {
                    LaunchLogoOverlay.showsOnLaunch = false
                    try? await Task.sleep(for: LaunchLogoOverlay.duration)
                    withAnimation(.easeInOut(duration: 0.35)) { showing = false }
                }
                .allowsHitTesting(false)
            }
        }
    }

    /// The launch logo plays when its setting is on and Reduce Motion is off.
    nonisolated static func shows(enabled: Bool, reduceMotion: Bool) -> Bool {
        enabled && !reduceMotion
    }
}

/// Whether Kura's logo plays for a moment when the app opens.
struct LaunchLogoSection: View {
    @AppStorage(LaunchLogoOverlay.settingKey) private var plays = true

    var body: some View {
        Section {
            Toggle("Logo Animation on Launch", isOn: $plays)
        } footer: {
            Text("Home Screen icons can't move, so the logo plays inside the app instead. It doesn't play when Reduce Motion is on.")
        }
    }
}

extension View {
    /// Plays Kura's logo over this view once, when the app starts.
    func launchLogo() -> some View { modifier(LaunchLogoOverlay()) }
}
