import SwiftUI
import UIKit

/// The player's touches: tap, double tap, hold, pinch, and swipes in either direction.
struct PlayerGestureView: UIViewRepresentable {
    struct Handlers {
        var tap: () -> Void = {}
        /// Where across the video, 0 to 1.
        var doubleTap: (CGFloat) -> Void = { _ in }
        var holdBegan: () -> Void = {}
        var holdEnded: () -> Void = {}
        /// Up and down: where it began across the video, and how far it went since, as a part of the height (up is positive).
        var verticalBegan: (CGFloat) -> Void = { _ in }
        var verticalMoved: (CGFloat) -> Void = { _ in }
        /// Sideways: how far it went since it began, as a part of the width.
        var horizontalBegan: () -> Void = {}
        var horizontalMoved: (CGFloat) -> Void = { _ in }
        var swipeEnded: () -> Void = {}
        /// Pinched out (true) or in.
        var pinched: (Bool) -> Void = { _ in }
    }

    let handlers: Handlers

    func makeCoordinator() -> Coordinator { Coordinator(handlers) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        let coordinator = context.coordinator

        let tap = UITapGestureRecognizer(target: coordinator, action: #selector(Coordinator.tapped))
        let doubleTap = UITapGestureRecognizer(target: coordinator, action: #selector(Coordinator.doubleTapped))
        doubleTap.numberOfTapsRequired = 2
        tap.require(toFail: doubleTap)
        let hold = UILongPressGestureRecognizer(target: coordinator, action: #selector(Coordinator.held))
        hold.minimumPressDuration = 0.4
        let pan = UIPanGestureRecognizer(target: coordinator, action: #selector(Coordinator.panned))
        pan.maximumNumberOfTouches = 1
        pan.delegate = coordinator
        let pinch = UIPinchGestureRecognizer(target: coordinator, action: #selector(Coordinator.pinched))
        for recognizer in [tap, doubleTap, hold, pan, pinch] { view.addGestureRecognizer(recognizer) }
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.handlers = handlers
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var handlers: Handlers
        private var isVertical = false

        init(_ handlers: Handlers) {
            self.handlers = handlers
        }

        @objc func tapped() {
            handlers.tap()
        }

        @objc func doubleTapped(_ recognizer: UITapGestureRecognizer) {
            handlers.doubleTap(fraction(of: recognizer))
        }

        @objc func held(_ recognizer: UILongPressGestureRecognizer) {
            switch recognizer.state {
            case .began: handlers.holdBegan()
            case .ended, .cancelled, .failed: handlers.holdEnded()
            default: break
            }
        }

        @objc func pinched(_ recognizer: UIPinchGestureRecognizer) {
            guard recognizer.state == .ended, abs(recognizer.scale - 1) > 0.1 else { return }
            handlers.pinched(recognizer.scale > 1)
        }

        @objc func panned(_ recognizer: UIPanGestureRecognizer) {
            guard let view = recognizer.view, view.bounds.width > 0, view.bounds.height > 0 else { return }
            let moved = recognizer.translation(in: view)
            switch recognizer.state {
            case .began:
                let velocity = recognizer.velocity(in: view)
                isVertical = abs(velocity.y) > abs(velocity.x)
                if isVertical { handlers.verticalBegan(fraction(of: recognizer)) } else { handlers.horizontalBegan() }
            case .changed:
                if isVertical {
                    handlers.verticalMoved(-moved.y / view.bounds.height)
                } else {
                    handlers.horizontalMoved(moved.x / view.bounds.width)
                }
            case .ended, .cancelled, .failed:
                handlers.swipeEnded()
            default:
                break
            }
        }

        private func fraction(of recognizer: UIGestureRecognizer) -> CGFloat {
            guard let view = recognizer.view, view.bounds.width > 0 else { return 0.5 }
            return recognizer.location(in: view).x / view.bounds.width
        }

        /// Swipes from the screen's edges are the system's (Control Center, Home, going back).
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let view = recognizer.view, recognizer is UIPanGestureRecognizer else { return true }
            let start = recognizer.location(in: view)
            return view.bounds.insetBy(dx: 24, dy: 32).contains(start)
        }
    }
}

/// What a swipe changes, shown while it goes on.
nonisolated enum PlayerAdjustment: Equatable, Sendable {
    case brightness(Double)
    case volume(Double)
    case seek(Double)
}

struct PlayerAdjustmentView: View {
    let adjustment: PlayerAdjustment

    var body: some View {
        VStack {
            HStack(spacing: 10) {
                switch adjustment {
                case .brightness(let value):
                    Image(systemName: "sun.max.fill")
                    bar(value)
                case .volume(let value):
                    Image(systemName: value <= 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    bar(value)
                case .seek(let seconds):
                    Image(systemName: "arrow.left.and.right")
                    Text(VideoPlayerView.formattedTime(seconds))
                        .monospacedDigit()
                }
            }
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(.black.opacity(0.55), in: Capsule())
            .padding(.top, 24)
            Spacer()
        }
        .allowsHitTesting(false)
    }

    private func bar(_ value: Double) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.25))
                Capsule().fill(.white).frame(width: geometry.size.width * min(max(value, 0), 1))
            }
        }
        .frame(width: 120, height: 5)
    }
}
