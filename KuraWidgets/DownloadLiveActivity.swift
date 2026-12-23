import ActivityKit
import KuraActivity
import SwiftUI
import WidgetKit

/// Download progress on the Lock Screen and in the Dynamic Island. Kura starts, updates and ends it,
/// and writes all of its text.
struct DownloadLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DownloadActivityAttributes.self) { context in
            DownloadLockScreenView(state: context.state, accent: context.attributes.color)
                .activityBackgroundTint(Color.black.opacity(0.35))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(DownloadActivityAttributes.downloadsURL)
        } dynamicIsland: { context in
            let state = context.state
            let accent = context.attributes.color
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    DownloadSymbol(state: state, accent: accent)
                        .font(.title2)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(verbatim: state.percent)
                        .font(.title3.weight(.semibold).monospacedDigit())
                        .foregroundStyle(accent)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        DownloadLines(state: state)
                        ProgressView(value: state.progress)
                            .tint(accent)
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                DownloadSymbol(state: state, accent: accent)
            } compactTrailing: {
                DownloadRing(state: state, accent: accent)
            } minimal: {
                DownloadRing(state: state, accent: accent)
            }
            .widgetURL(DownloadActivityAttributes.downloadsURL)
            .keylineTint(accent)
        }
    }
}

private extension DownloadActivityAttributes {
    var color: Color {
        guard accent.count == 3 else { return .accentColor }
        return Color(red: accent[0], green: accent[1], blue: accent[2])
    }
}

private extension DownloadActivityAttributes.ContentState {
    var percent: String {
        min(max(progress, 0), 1).formatted(.percent.precision(.fractionLength(0)))
    }

    var symbol: String {
        switch phase {
        case .downloading: isVideo ? "play.rectangle.fill" : "book.fill"
        case .paused: "pause.circle.fill"
        case .waiting: "wifi.exclamationmark"
        case .finished: "checkmark.circle.fill"
        }
    }
}

private struct DownloadLockScreenView: View {
    let state: DownloadActivityAttributes.ContentState
    let accent: Color

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            DownloadSymbol(state: state, accent: accent)
                .font(.title)
                .frame(width: 36)
            VStack(alignment: .leading, spacing: 6) {
                DownloadLines(state: state)
                ProgressView(value: state.progress)
                    .tint(accent)
            }
        }
        .padding(16)
        .foregroundStyle(.white)
    }
}

/// The title, the chapter or episode, and where the queue stands.
private struct DownloadLines: View {
    let state: DownloadActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: state.title)
                .font(.headline)
                .lineLimit(1)
            HStack(spacing: 6) {
                if !state.item.isEmpty {
                    Text(verbatim: state.item)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Text(verbatim: state.status)
                    .monospacedDigit()
                    .layoutPriority(1)
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
    }
}

private struct DownloadSymbol: View {
    let state: DownloadActivityAttributes.ContentState
    let accent: Color

    var body: some View {
        Image(systemName: state.symbol)
            .foregroundStyle(accent)
    }
}

/// The queue's progress as a small ring, for the compact and minimal Dynamic Island.
private struct DownloadRing: View {
    let state: DownloadActivityAttributes.ContentState
    let accent: Color

    var body: some View {
        if state.phase == .finished {
            Image(systemName: "checkmark")
                .font(.caption.weight(.bold))
                .foregroundStyle(accent)
        } else {
            ProgressView(value: state.progress)
                .progressViewStyle(.circular)
                .tint(accent)
                .frame(width: 18, height: 18)
        }
    }
}
