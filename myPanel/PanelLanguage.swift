import SwiftUI

nonisolated enum PanelLanguage: String, Sendable {
    case chinese = "zh-Hans"
    case english = "en"

    static let preferenceKey = "panelLanguage"

    private static let englishBundle = Bundle.main.url(forResource: "en", withExtension: "lproj")
        .flatMap { Bundle(url: $0) }

    var locale: Locale { Locale(identifier: rawValue) }
    var other: Self { self == .chinese ? .english : .chinese }
    var name: String { self == .chinese ? "中文" : "English" }

    func text(_ key: String, _ arguments: String...) -> String {
        text(key, arguments: arguments)
    }

    fileprivate func text(_ key: String, arguments: [String]) -> String {
        let translation = self == .english
            ? Self.englishBundle?.localizedString(forKey: key, value: key, table: "Panel") ?? key
            : key
        guard !arguments.isEmpty else { return translation }
        return String(format: translation, locale: locale, arguments: arguments)
    }
}

nonisolated struct PanelMessage: Sendable {
    let key: String
    let arguments: [String]

    init(_ key: String, _ arguments: String...) {
        self.key = key
        self.arguments = arguments
    }

    func text(in language: PanelLanguage) -> String {
        language.text(key, arguments: arguments)
    }
}

extension EnvironmentValues {
    @Entry var panelLanguage = PanelLanguage.chinese
}
