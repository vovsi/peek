import AppKit

/// Turns trackpad frames into "drag the focused window, then fly it back".
final class GestureController {
    private enum State {
        case idle
        case candidate(start: CGPoint)
        case dragging(start: CGPoint, base: CGPoint)
    }

    private let mover = WindowMover()
    private var state: State = .idle
    private var lostSince: Double?

    /// Normalized centroid travel before the gesture grabs the window (filters taps).
    private let activationDistance: CGFloat = 0.012
    /// How long the finger count may differ before the drag ends (filters sensor noise).
    private let releaseGrace: Double = 0.03
    /// Trackpad height relative to its width, so vertical and horizontal speed feel equal.
    private let trackpadAspect: CGFloat = 0.68

    func handle(_ frame: TouchFrame) {
        let settings = Settings.shared
        guard settings.isEnabled, WindowMover.isTrusted else {
            cancel()
            return
        }

        if frame.count == settings.fingerCount {
            lostSince = nil
            process(centroid: frame.centroid)
            return
        }

        switch state {
        case .idle:
            return
        case .candidate:
            state = .idle
        case .dragging:
            if frame.count == 0 {
                release()
            } else if let since = lostSince {
                if frame.timestamp - since >= releaseGrace { release() }
            } else {
                lostSince = frame.timestamp
            }
        }
    }

    private func process(centroid: CGPoint) {
        switch state {
        case .idle:
            state = .candidate(start: centroid)
        case .candidate(let start):
            guard hypot(centroid.x - start.x, centroid.y - start.y) >= activationDistance else { return }
            guard let base = mover.grabFocusedWindow() else {
                state = .idle
                return
            }
            state = .dragging(start: centroid, base: base)
        case .dragging(let start, let base):
            let scale = pointsPerTrackpadWidth()
            let dx = (centroid.x - start.x) * scale
            let dy = -(centroid.y - start.y) * scale * trackpadAspect
            mover.move(to: CGPoint(x: base.x + dx, y: base.y + dy))
        }
    }

    private func release() {
        state = .idle
        lostSince = nil
        mover.returnToOrigin()
    }

    private func cancel() {
        if case .dragging = state { mover.returnToOrigin() }
        state = .idle
        lostSince = nil
    }

    private func pointsPerTrackpadWidth() -> CGFloat {
        let width = NSScreen.main?.frame.width ?? 1440
        return width * CGFloat(Settings.shared.sensitivity)
    }
}
