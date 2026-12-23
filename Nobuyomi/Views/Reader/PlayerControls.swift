import SwiftUI
import SourceKit

/// How much room the player's controls take. Held upright, the video is a short 16:9 frame above the
/// episodes, so the controls step down until they fit inside it.
enum PlayerControlsSize {
    /// The full set, as on a video that fills the screen.
    case regular
    /// Smaller middle buttons and shorter pills.
    case compact
    /// The top bar, the middle buttons and the time bar only. The pills are in the settings and
    /// gestures, or a turn of the phone away.
    case minimal
}

extension VideoPlayerView {
    func controls(video: Anime.Video) -> some View {
        ZStack {
            // Shading so white controls read over bright video.
            VStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(0.7), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: portrait ? 80 : 130)
                Spacer(minLength: 0)
                LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom)
                    .frame(height: portrait ? 100 : 170)
            }
            .ignoresSafeArea(edges: bleed)
            .allowsHitTesting(false)

            // One set of controls, sized to the video's frame so none is ever cut off. (Measuring
            // three sets to pick one built every button three times over.)
            GeometryReader { geometry in
                controlStack(video: video, size: Self.controlsSize(forHeight: geometry.size.height))
                    .frame(width: geometry.size.width, height: geometry.size.height)
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
        .clipped()
    }

    /// The largest set of controls that fits a frame this tall, in points.
    static func controlsSize(forHeight height: CGFloat) -> PlayerControlsSize {
        if height >= 260 { return .regular }
        if height >= 200 { return .compact }
        return .minimal
    }

    private func controlStack(video: Anime.Video, size: PlayerControlsSize) -> some View {
        VStack(spacing: 0) {
            topBar(video: video)
            Spacer(minLength: size == .regular ? 8 : 2)
            centerControls(compact: size != .regular)
            Spacer(minLength: size == .regular ? 8 : 2)
            bottomBar(size: size)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, size == .regular ? 8 : 4)
    }

    private func centerControls(compact: Bool) -> some View {
        HStack(spacing: compact ? 36 : 44) {
            iconButton("gobackward.10", label: "Back 10 Seconds", size: compact ? 22 : 26) { playerChrome.skip(by: -10); scheduleHide() }
            Button {
                playerChrome.togglePlay()
                scheduleHide()
            } label: {
                ZStack {
                    if playerChrome.isBuffering {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            .scaleEffect(compact ? 1 : 1.3)
                    } else {
                        Image(systemName: playerChrome.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: compact ? 24 : 34, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: compact ? 50 : 70, height: compact ? 50 : 70)
                .background(.white.opacity(0.16), in: Circle())
            }
            .accessibilityLabel(Text(playerChrome.isPlaying ? "Pause" : "Play"))
            iconButton("goforward.10", label: "Forward 10 Seconds", size: compact ? 22 : 26) { playerChrome.skip(by: 10); scheduleHide() }
        }
    }

    private func bottomBar(size: PlayerControlsSize) -> some View {
        let duration = max(screenModel.duration, 0)
        let shown = scrubTime ?? playerChrome.pendingSeek ?? screenModel.currentTime
        return VStack(spacing: size == .regular ? 6 : 2) {
            HStack(spacing: 10) {
                Text(Self.formattedTime(shown))
                    .monospacedDigit()
                Slider(
                    value: Binding(
                        get: { min(shown, max(duration, 1)) },
                        set: { scrubTime = $0 }
                    ),
                    in: 0...max(duration, 1),
                    onEditingChanged: { editing in
                        if editing {
                            hideTask?.cancel()
                        } else if let target = scrubTime {
                            playerChrome.seek(to: target)
                            scrubTime = nil
                            scheduleHide()
                        }
                    }
                )
                .tint(.nobuAccent)
                .seekPreview(time: scrubTime, surface: screenModel.playbackSurface)
                Text(duration > 0 ? Self.formattedTime(duration) : "--:--")
                    .monospacedDigit()
                if size == .minimal {
                    // The one pill kept: turning sideways brings back the rest.
                    iconButton("rotate.right", label: "Rotate") { OrientationLock.toggle() }
                }
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(.white)

            if size != .minimal {
                pills(compact: size == .compact)
            }
        }
    }

    private func pills(compact: Bool) -> some View {
        HStack(spacing: 8) {
            pillButton("lock.fill", title: nil, label: "Lock Controls", compact: compact) {
                locked = true
                scheduleHide()
            }
            pillButton(
                playerChrome.fillsScreen ? "rectangle.arrowtriangle.2.inward" : "rectangle.arrowtriangle.2.outward",
                title: nil,
                label: "Fill Screen",
                compact: compact
            ) {
                setFillsScreen(!playerChrome.fillsScreen)
            }
            pillButton("rotate.right", title: nil, label: "Rotate", compact: compact) {
                OrientationLock.toggle()
            }
            Spacer()
            scriptButtonPills(compact: compact)
            pillButton("forward.fill", title: "+\(preferences.skipLength)s", label: "Skip Forward", compact: compact) {
                playerChrome.skip(by: Double(preferences.skipLength))
                scheduleHide()
            }
            if let onNextEpisode {
                pillButton("forward.end.fill", title: String(localized: "Next"), label: "Next Episode", compact: compact) {
                    onNextEpisode()
                }
            }
        }
    }
}
