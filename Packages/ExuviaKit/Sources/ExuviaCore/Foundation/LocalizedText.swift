import Foundation

/// A piece of user-facing content text available in several languages.
///
/// Content (exercises, activities, programs) ships as versioned JSON where every
/// user-facing string is an object keyed by BCP-47 language code:
/// `{ "en": "Butterfly Stretch", "es": "Estiramiento mariposa" }`.
/// English is the mandatory fallback language.
public struct LocalizedText: Codable, Hashable, Sendable, ExpressibleByStringLiteral {
    public static let fallbackLanguage = "en"
    public static let supportedLanguages = ["en", "es"]

    public var values: [String: String]

    public init(_ values: [String: String]) {
        self.values = values
    }

    public init(stringLiteral value: String) {
        self.values = [Self.fallbackLanguage: value]
    }

    public init(en: String, es: String) {
        self.values = ["en": en, "es": es]
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let single = try? container.decode(String.self) {
            values = [Self.fallbackLanguage: single]
        } else {
            values = try container.decode([String: String].self)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(values)
    }

    /// Resolves the text for a language code such as "es" or "es-AR".
    public func resolve(_ languageCode: String) -> String {
        let base = String(languageCode.prefix(2)).lowercased()
        return values[base] ?? values[Self.fallbackLanguage] ?? values.values.first ?? ""
    }

    public var missingLanguages: [String] {
        Self.supportedLanguages.filter { (values[$0] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
}

public enum Language {
    /// The language the app is currently presenting content in.
    /// Derived from the app's preferred localization so content and UI always agree.
    public static var current: String {
        let preferred = Bundle.main.preferredLocalizations.first ?? Locale.current.language.languageCode?.identifier ?? "en"
        let code = String(preferred.prefix(2)).lowercased()
        return LocalizedText.supportedLanguages.contains(code) ? code : LocalizedText.fallbackLanguage
    }
}
