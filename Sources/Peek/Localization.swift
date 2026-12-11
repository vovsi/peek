import Foundation

enum Language: String, CaseIterable {
    case english = "en"
    case russian = "ru"

    /// Shown in the language menu in its own language.
    var nativeName: String {
        switch self {
        case .english: return "English"
        case .russian: return "Русский"
        }
    }
}

/// Looks strings up in the selected language's .lproj, independent of the system language.
enum L10n {
    private static var cache: [Language: Bundle] = [:]

    static func t(_ key: String, _ args: CVarArg...) -> String {
        let format = bundle(for: Settings.shared.language).localizedString(forKey: key, value: nil, table: nil)
        return args.isEmpty ? format : String(format: format, arguments: args)
    }

    private static func bundle(for language: Language) -> Bundle {
        if let cached = cache[language] { return cached }
        let bundle = Bundle.main.path(forResource: language.rawValue, ofType: "lproj").flatMap(Bundle.init(path:))
            ?? Bundle.main
        cache[language] = bundle
        return bundle
    }
}
