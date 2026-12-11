import AppKit
import ApplicationServices

/// Moves another app's window through the Accessibility API.
final class WindowMover {
    private(set) var window: AXUIElement?
    private(set) var origin: CGPoint = .zero

    private var animationTimer: Timer?

    var isReturning: Bool { animationTimer != nil }

    static var isTrusted: Bool { AXIsProcessTrusted() }

    static func requestTrust() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    /// Grabs the focused window of the frontmost app. Returns its current position.
    /// If that window is still flying back from a previous peek, keeps the original origin.
    func grabFocusedWindow() -> CGPoint? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }

        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(appElement, 0.2)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let focused = value as! AXUIElement
        AXUIElementSetMessagingTimeout(focused, 0.2)

        if Self.boolAttribute(focused, "AXFullScreen") == true { return nil }
        guard let current = Self.position(of: focused) else { return nil }

        if isReturning, let window, CFEqual(window, focused) {
            stopAnimation()
            return current
        }
        if isReturning { finishReturnImmediately() }

        window = focused
        origin = current
        return current
    }

    func move(to point: CGPoint) {
        guard let window else { return }
        Self.setPosition(of: window, to: point)
    }

    /// Smoothly flies the window back to where it was grabbed.
    func returnToOrigin(duration: TimeInterval = 0.28) {
        guard let window, let from = Self.position(of: window) else {
            reset()
            return
        }
        let to = origin
        if hypot(from.x - to.x, from.y - to.y) < 1 {
            reset()
            return
        }
        stopAnimation()
        let start = CACurrentMediaTime()
        let timer = Timer(timeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            let t = min(1, (CACurrentMediaTime() - start) / duration)
            let eased = 1 - pow(1 - t, 3)
            let p = CGPoint(x: from.x + (to.x - from.x) * eased, y: from.y + (to.y - from.y) * eased)
            Self.setPosition(of: window, to: p)
            if t >= 1 { self.reset() }
        }
        RunLoop.main.add(timer, forMode: .common)
        animationTimer = timer
    }

    private func finishReturnImmediately() {
        if let window { Self.setPosition(of: window, to: origin) }
        reset()
    }

    private func stopAnimation() {
        animationTimer?.invalidate()
        animationTimer = nil
    }

    private func reset() {
        stopAnimation()
        window = nil
    }

    // MARK: - AX helpers

    private static func position(of element: AXUIElement) -> CGPoint? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(value as! AXValue, .cgPoint, &point) ? point : nil
    }

    private static func setPosition(of element: AXUIElement, to point: CGPoint) {
        var p = point
        guard let value = AXValueCreate(.cgPoint, &p) else { return }
        AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, value)
    }

    private static func boolAttribute(_ element: AXUIElement, _ name: String) -> Bool? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return (value as? NSNumber)?.boolValue
    }
}
