import Foundation

/// A single trackpad frame reduced to what the gesture logic needs.
struct TouchFrame {
    /// Number of fingers currently touching the surface.
    let count: Int
    /// Average normalized position of the touching fingers (0...1, y grows upwards).
    let centroid: CGPoint
    let timestamp: Double
}

/// Reads raw trackpad contacts through the private MultitouchSupport framework.
/// The framework is loaded at runtime because the SDK ships no stubs for it.
final class TouchMonitor {
    static let shared = TouchMonitor()

    /// Called on the main thread. Consecutive frames with the same finger count are coalesced.
    var onFrame: ((TouchFrame) -> Void)?

    private typealias ContactCallback = @convention(c) (
        UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32
    ) -> Int32
    private typealias CreateListFn = @convention(c) () -> Unmanaged<CFMutableArray>?
    private typealias RegisterFn = @convention(c) (UnsafeMutableRawPointer?, ContactCallback) -> Void
    private typealias StartFn = @convention(c) (UnsafeMutableRawPointer?, Int32) -> Void
    private typealias StopFn = @convention(c) (UnsafeMutableRawPointer?) -> Void

    private var createList: CreateListFn?
    private var register: RegisterFn?
    private var unregister: RegisterFn?
    private var start: StartFn?
    private var stop: StopFn?

    private var devices: [UnsafeMutableRawPointer] = []
    private var deviceList: CFMutableArray?

    private let lock = NSLock()
    private var pending: [TouchFrame] = []
    private var drainScheduled = false

    // Layout of the framework's per-finger struct (96 bytes).
    private static let fingerStride = 96
    private static let stateOffset = 20
    private static let posXOffset = 32
    private static let posYOffset = 36
    private static let stateMakeTouch: Int32 = 4
    private static let stateTouching: Int32 = 5

    private static let callback: ContactCallback = { _, data, count, timestamp, _ in
        TouchMonitor.shared.handle(data: data, count: Int(count), timestamp: timestamp)
        return 0
    }

    private init() {
        let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        guard let handle = dlopen(path, RTLD_NOW) else {
            NSLog("Peek: cannot load MultitouchSupport")
            return
        }
        func sym<T>(_ name: String, _: T.Type) -> T? {
            guard let ptr = dlsym(handle, name) else { return nil }
            return unsafeBitCast(ptr, to: T.self)
        }
        createList = sym("MTDeviceCreateList", CreateListFn.self)
        register = sym("MTRegisterContactFrameCallback", RegisterFn.self)
        unregister = sym("MTUnregisterContactFrameCallback", RegisterFn.self)
        start = sym("MTDeviceStart", StartFn.self)
        stop = sym("MTDeviceStop", StopFn.self)
    }

    var isAvailable: Bool { createList != nil && register != nil && start != nil }

    func startMonitoring() {
        stopMonitoring()
        guard let createList, let register, let start,
              let list = createList()?.takeRetainedValue() else { return }
        deviceList = list
        for i in 0..<CFArrayGetCount(list) {
            guard let raw = CFArrayGetValueAtIndex(list, i) else { continue }
            let device = UnsafeMutableRawPointer(mutating: raw)
            register(device, TouchMonitor.callback)
            start(device, 0)
            devices.append(device)
        }
    }

    func stopMonitoring() {
        for device in devices {
            unregister?(device, TouchMonitor.callback)
            stop?(device)
        }
        devices.removeAll()
        deviceList = nil
    }

    /// Restarts devices: needed after sleep and when a trackpad is (re)connected.
    func restart() {
        startMonitoring()
    }

    // Runs on the framework's thread.
    private func handle(data: UnsafeMutableRawPointer?, count: Int, timestamp: Double) {
        var touching = 0
        var sumX: Float = 0
        var sumY: Float = 0
        if let data {
            for i in 0..<count {
                let base = i * Self.fingerStride
                let state = data.load(fromByteOffset: base + Self.stateOffset, as: Int32.self)
                guard state == Self.stateMakeTouch || state == Self.stateTouching else { continue }
                sumX += data.load(fromByteOffset: base + Self.posXOffset, as: Float.self)
                sumY += data.load(fromByteOffset: base + Self.posYOffset, as: Float.self)
                touching += 1
            }
        }
        let centroid = touching > 0
            ? CGPoint(x: CGFloat(sumX) / CGFloat(touching), y: CGFloat(sumY) / CGFloat(touching))
            : .zero
        enqueue(TouchFrame(count: touching, centroid: centroid, timestamp: timestamp))
    }

    private func enqueue(_ frame: TouchFrame) {
        lock.lock()
        if let last = pending.last, last.count == frame.count {
            pending[pending.count - 1] = frame
        } else {
            pending.append(frame)
        }
        let needsSchedule = !drainScheduled
        drainScheduled = true
        lock.unlock()

        if needsSchedule {
            DispatchQueue.main.async { [weak self] in self?.drain() }
        }
    }

    private func drain() {
        lock.lock()
        let frames = pending
        pending.removeAll(keepingCapacity: true)
        drainScheduled = false
        lock.unlock()
        frames.forEach { onFrame?($0) }
    }
}
