import Observation
import SwiftUI

/// What a player button runs its mpv commands on.
@MainActor
protocol MPVButtonTarget: AnyObject {
    /// Returns mpv's error, or nil when the line worked.
    func runCommandLine(_ text: String) async -> String?
    func expandText(_ text: String) async -> String
}

#if canImport(Libmpv)
extension MPVPlaybackSurface: MPVButtonTarget {}
#endif

/// The player's own buttons from Settings and input.conf, and what they did to themselves
/// (a new title, hidden) while this player is open.
@MainActor
@Observable
final class PlayerScriptButtons {
    /// What the player does for a button besides mpv's commands.
    struct Handlers {
        var message: @MainActor (String) -> Void
        var controls: @MainActor (MPVButtonAction.Change) -> Void
        var nextEpisode: (@MainActor () -> Void)?
    }

    private(set) var buttons: [MPVButton] = []
    private var titles: [Int: String] = [:]
    private var hidden: Set<Int> = []
    @ObservationIgnored private weak var startedOn: AnyObject?

    /// Shown in the player itself.
    var primary: MPVButton? {
        buttons.first { $0.isPrimary && !hidden.contains($0.id) }
    }

    func title(of button: MPVButton) -> String {
        titles[button.id] ?? button.title
    }

    func reload(_ loaded: [MPVButton] = MPVButtons.all()) {
        if loaded != buttons { buttons = loaded }
    }

    /// Reads the buttons again and runs their startup lines, once for each mpv player.
    func start(on target: any MPVButtonTarget, handlers: Handlers) async {
        guard startedOn !== target else { return }
        startedOn = target
        titles = [:]
        hidden = []
        reload()
        for button in buttons where !button.startup.isEmpty {
            await run(button, lines: button.startup, on: target, handlers: handlers)
        }
    }

    func press(_ button: MPVButton, long: Bool = false, on target: any MPVButtonTarget, handlers: Handlers) async {
        await run(button, lines: long ? button.longPress : button.press, on: target, handlers: handlers)
    }

    private func run(_ button: MPVButton, lines: String, on target: any MPVButtonTarget, handlers: Handlers) async {
        let program = MPVButtons.program(lines, id: button.id, isPrimary: button.isPrimary)
        if let problem = program.problem {
            handlers.message(String(localized: "\u{201C}\(title(of: button))\u{201D} can't run here. \(problem)"))
            return
        }
        for action in program.actions {
            switch action {
            case .mpv(let command):
                if let error = await target.runCommandLine(command) {
                    handlers.message(String(localized: "\u{201C}\(title(of: button))\u{201D}: mpv refused \(command) (\(error))."))
                    return
                }
            case .showText(let text):
                handlers.message(await target.expandText(text))
            case .controls(let change):
                handlers.controls(change)
            case .nextEpisode:
                handlers.nextEpisode?()
            case .title(let new):
                titles[button.id] = new
            case .visibility(let change):
                let hide = switch change {
                case .hide: true
                case .show: false
                case .toggle: !hidden.contains(button.id)
                }
                if hide { hidden.insert(button.id) } else { hidden.remove(button.id) }
            }
        }
    }
}

// MARK: - In the player

extension VideoPlayerView {
    #if canImport(Libmpv)
    var buttonTarget: MPVPlaybackSurface? { screenModel.playbackSurface as? MPVPlaybackSurface }
    #else
    var buttonTarget: (any MPVButtonTarget)? { nil }
    #endif

    /// The primary button and a menu of all of them, while the video plays in mpv.
    @ViewBuilder
    func scriptButtonPills(compact: Bool) -> some View {
        if let target = buttonTarget, !scriptButtons.buttons.isEmpty {
            if !compact, let primary = scriptButtons.primary {
                ScriptButtonPill(title: scriptButtons.title(of: primary), compact: compact, hasLongPress: !primary.longPress.isEmpty) { long in
                    Task { await scriptButtons.press(primary, long: long, on: target, handlers: scriptButtonHandlers()) }
                    scheduleHide()
                }
            }
            Menu {
                ForEach(scriptButtons.buttons) { button in
                    let problem = MPVButtons.program(button.press, id: button.id, isPrimary: button.isPrimary).problem
                    Button {
                        Task { await scriptButtons.press(button, on: target, handlers: scriptButtonHandlers()) }
                    } label: {
                        Label(scriptButtons.title(of: button), systemImage: problem == nil ? (button.isPrimary ? "star.fill" : "wand.and.stars") : "exclamationmark.triangle")
                    }
                    if !button.longPress.isEmpty {
                        Button {
                            Task { await scriptButtons.press(button, long: true, on: target, handlers: scriptButtonHandlers()) }
                        } label: {
                            Label("\(scriptButtons.title(of: button)), Long Press", systemImage: "hand.tap")
                        }
                    }
                }
            } label: {
                ScriptButtonPill.label(systemImage: "wand.and.stars", title: nil, compact: compact)
            }
            .accessibilityLabel(Text("Player Buttons"))
        }
    }
}

/// A pill like the player's others, with a long press when the button has one.
struct ScriptButtonPill: View {
    let title: String
    let compact: Bool
    let hasLongPress: Bool
    let action: (_ long: Bool) -> Void

    var body: some View {
        Self.label(systemImage: "wand.and.stars", title: title, compact: compact)
            .onTapGesture { action(false) }
            .onLongPressGesture(minimumDuration: 0.5) {
                if hasLongPress { action(true) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(title))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action(false) }
            .accessibilityAction(named: Text("Long Press")) { if hasLongPress { action(true) } }
    }

    static func label(systemImage: String, title: String?, compact: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: systemImage)
            if let title {
                Text(title)
                    .lineLimit(1)
                    .frame(maxWidth: 120)
            }
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, title == nil ? 10 : 12)
        .padding(.vertical, compact ? 5 : 7)
        .nobuGlass(in: Capsule())
        .frame(minHeight: compact ? 32 : 44)
        .contentShape(Rectangle())
    }
}
