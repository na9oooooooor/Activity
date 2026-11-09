import SwiftUI

nonisolated enum AppLanguage: String, CaseIterable, Identifiable {
    case system
    case english = "en"
    case thai = "th"

    static let storageKey = "enough.appLanguage"

    var id: String { rawValue }

    static var selected: Self {
        UserDefaults.standard.string(forKey: storageKey)
            .flatMap(Self.init(rawValue:)) ?? .system
    }

    var localeOverride: Locale? {
        self == .system ? nil : Locale(identifier: rawValue)
    }

    static var currentLocale: Locale {
        selected.localeOverride ?? .autoupdatingCurrent
    }

    static func localized(_ resource: LocalizedStringResource, locale: Locale? = nil) -> String {
        var resource = resource
        if let locale = locale ?? selected.localeOverride {
            resource.locale = locale
        }
        return String(localized: resource)
    }

    // Some display names come from stored values or a catalog of workout types.
    static func text(_ key: String) -> String {
        let language = selected
        if language == .system {
            return Bundle.main.localizedString(forKey: key, value: key, table: nil)
        }
        guard let url = Bundle.main.url(forResource: language.rawValue, withExtension: "lproj"),
              let bundle = Bundle(url: url) else { return key }
        return bundle.localizedString(forKey: key, value: key, table: nil)
    }
}

struct AppLanguagePicker: View {
    @AppStorage(AppLanguage.storageKey)
    private var language: AppLanguage = .system

    var body: some View {
        Picker(selection: $language) {
            Text("Use device language").tag(AppLanguage.system)
            Text(verbatim: "English").tag(AppLanguage.english)
            Text(verbatim: "ไทย").tag(AppLanguage.thai)
        } label: {
            Label("Language / ภาษา", systemImage: "globe")
        }
        .pickerStyle(.menu)
    }
}
