import Foundation

final class Settings {
    static let shared = Settings()

    private let defaults = UserDefaults.standard

    private enum Key {
        static let enabled = "enabled"
        static let fingers = "fingerCount"
        static let sensitivity = "sensitivity"
        static let language = "language"
        static let announcedUpdate = "announcedUpdateCommit"
    }

    static let fingerOptions = [3, 4]
    static let sensitivityOptions: [(key: String, value: Double)] = [
        ("speed.slow", 1.0), ("speed.normal", 1.5), ("speed.fast", 2.2),
    ]

    private init() {
        defaults.register(defaults: [
            Key.enabled: true,
            Key.fingers: 3,
            Key.sensitivity: 1.5,
            Key.language: Language.english.rawValue,
        ])
    }

    var isEnabled: Bool {
        get { defaults.bool(forKey: Key.enabled) }
        set { defaults.set(newValue, forKey: Key.enabled) }
    }

    var fingerCount: Int {
        get { defaults.integer(forKey: Key.fingers) }
        set { defaults.set(newValue, forKey: Key.fingers) }
    }

    var sensitivity: Double {
        get { defaults.double(forKey: Key.sensitivity) }
        set { defaults.set(newValue, forKey: Key.sensitivity) }
    }

    var language: Language {
        get { Language(rawValue: defaults.string(forKey: Key.language) ?? "") ?? .english }
        set { defaults.set(newValue.rawValue, forKey: Key.language) }
    }

    /// Last remote commit we already showed an "update available" alert for.
    var announcedUpdateCommit: String? {
        get { defaults.string(forKey: Key.announcedUpdate) }
        set { defaults.set(newValue, forKey: Key.announcedUpdate) }
    }
}
