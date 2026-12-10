import SwiftUI

enum AppAppearance: String, CaseIterable, Identifiable {
    static let storageKey = "appAppearance"

    case system
    case light
    case dark

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return "Hệ thống"
        case .light: return "Sáng"
        case .dark: return "Tối"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum AppLanguage: String, Identifiable {
    static let storageKey = "appLanguage"

    case english = "en"
    case indonesian = "id"
    case vietnamese = "vi"
    case portugueseBrazil = "pt-BR"
    case darija = "ary"
    case arabic = "ar"
    case traditionalChinese = "zh-Hant"
    case simplifiedChinese = "zh-Hans"

    static let allCases: [AppLanguage] = [.english, .indonesian, .vietnamese, .portugueseBrazil, .darija, .arabic, .traditionalChinese]

    var id: String { rawValue }
    var locale: Locale { Locale(identifier: rawValue) }

    var displayName: String {
        switch self {
        case .english: return "English"
        case .indonesian: return "Bahasa Indonesia"
        case .vietnamese: return "Tiếng Việt"
        case .portugueseBrazil: return "Português (Brasil)"
        case .darija: return "Darija (المغرب)"
        case .arabic: return "العربية"
        case .traditionalChinese: return "繁體中文"
        case .simplifiedChinese: return "简体中文"
        }
    }

    func text(_ key: String) -> String {
        localizedBundle.localizedString(forKey: key, value: key, table: nil)
    }

    func text(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: text(key), locale: locale, arguments: arguments)
    }

    private var localizedBundle: Bundle {
        let resource = self == .traditionalChinese ? "zh-Hans" : rawValue
        guard let path = Bundle.main.path(forResource: resource, ofType: "lproj"),
              let bundle = Bundle(path: path) else {
            if let englishPath = Bundle.main.path(forResource: "en", ofType: "lproj"), let english = Bundle(path: englishPath) { return english }
            return .main
        }
        return bundle
    }
}

private struct AppLanguageEnvironmentKey: EnvironmentKey {
    static let defaultValue = AppLanguage.english
}

extension EnvironmentValues {
    var appLanguage: AppLanguage {
        get { self[AppLanguageEnvironmentKey.self] }
        set { self[AppLanguageEnvironmentKey.self] = newValue }
    }
}

extension ExploitStatus {
    func displayText(language: AppLanguage) -> String {
        switch self {
        case .notStarted:
            return language.text("status.not_attempted")
        case .success(let method):
            let localizedMethod: String
            switch method {
            case "Simulator preview":
                localizedMethod = language.text("method.simulator_preview")
            case "worse_query":
                localizedMethod = language.text("method.worse_query")
            case "kexploit":
                localizedMethod = language.text("method.kexploit")
            default:
                localizedMethod = method
            }
            return language.text("status.ok_via", localizedMethod)
        case .failed(let method, let code):
            return language.text("status.failed_via", method, code)
        case .unsupported(let message):
            return language.text("status.unsupported_reason", message)
        }
    }
}
