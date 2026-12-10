import Foundation

public enum AppVersion {
    public static let current = "3.3.0"
}

public enum AppLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
    case indonesian = "id"
    case english = "en"
    case system = "system"

    public var id: String { rawValue }

    public var resolved: AppLanguage {
        resolved(preferredLanguages: Locale.preferredLanguages)
    }

    public func resolved(preferredLanguages: [String]) -> AppLanguage {
        switch self {
        case .indonesian:
            return .indonesian
        case .english:
            return .english
        case .system:
            if let first = preferredLanguages.first?.lowercased(), first.hasPrefix("id") {
                return .indonesian
            }
            return .english
        }
    }

    public var displayName: String {
        switch self {
        case .indonesian:
            return "Bahasa Indonesia"
        case .english:
            return "English"
        case .system:
            return L10n.tr("Ikuti Sistem", "Follow System")
        }
    }
}

public enum L10n {
    private final class LanguageBox: @unchecked Sendable {
        private let lock = NSLock()
        private var currentLanguage: AppLanguage = .indonesian

        func get() -> AppLanguage {
            lock.lock()
            defer { lock.unlock() }
            return currentLanguage
        }

        func set(_ newValue: AppLanguage) {
            lock.lock()
            defer { lock.unlock() }
            currentLanguage = newValue
        }
    }

    private static let box = LanguageBox()

    public static var language: AppLanguage {
        get { box.get() }
        set { box.set(newValue) }
    }

    public static func tr(_ id: String, _ en: String, language overrideLanguage: AppLanguage? = nil) -> String {
        let effective = (overrideLanguage ?? box.get()).resolved
        return effective == .english ? en : id
    }
}
