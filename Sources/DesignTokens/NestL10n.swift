import Foundation
import Observation

/// Supported interface languages for NestClean (live reactive switching with zero app restart!).
public enum AppLanguage: String, CaseIterable, Codable, Identifiable, Sendable {
    case system
    case zhHans = "zh-Hans"
    case en

    public var id: String { rawValue }

    @MainActor
    public var displayName: String {
        switch self {
        case .system: return L("跟随系统", "System Default")
        case .zhHans: return "简体中文"
        case .en: return "English"
        }
    }
}

/// Zero-dependency reactive localization store for pure SwiftPM macOS apps.
/// Reading `NestL10n.shared.isEnglish` inside any SwiftUI view automatically subscribes
/// that view to instant 0ms language switches when toggled in Settings!
@MainActor
@Observable
public final class NestL10n {
    public static let shared = NestL10n()

    public var language: AppLanguage {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: "nestclean.language")
        }
    }

    public init() {
        if let envLang = ProcessInfo.processInfo.environment["NESTCLEAN_LANG"] {
            if envLang.lowercased().hasPrefix("en") {
                self.language = .en
                return
            } else if envLang.lowercased().hasPrefix("zh") {
                self.language = .zhHans
                return
            }
        }
        if let saved = UserDefaults.standard.string(forKey: "nestclean.language"),
           let parsed = AppLanguage(rawValue: saved) {
            self.language = parsed
        } else {
            self.language = .system
        }
    }

    public var isEnglish: Bool {
        switch language {
        case .en:
            return true
        case .zhHans:
            return false
        case .system:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "zh"
            return !preferred.hasPrefix("zh")
        }
    }
}

/// Concise reactive bilingual helper: automatically observes `NestL10n.shared` inside SwiftUI bodies!
@MainActor
@inline(__always)
public func L(_ zh: String, _ en: String) -> String {
    NestL10n.shared.isEnglish ? en : zh
}
