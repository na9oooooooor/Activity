import SwiftUI

enum AppAppearance:
    String,
    CaseIterable,
    Identifiable {

    case system
    case light
    case dark

    static let storageKey =
        "selectedAppearance"

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .system: return AppLanguage.localized("System")
        case .light: return AppLanguage.localized("Light")
        case .dark: return AppLanguage.localized("Dark")
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system:
            return nil

        case .light:
            return .light

        case .dark:
            return .dark
        }
    }
}
