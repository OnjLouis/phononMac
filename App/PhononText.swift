import Foundation
import SpeechCore

// UI locale must not depend on the selected speech language or the voice's locale.
enum PhononText {
    static let preference = "interfaceLanguage"
    static let languages = ["ar", "de", "en", "es", "fi", "fr", "hi", "it", "ja", "ko", "nb", "nl", "pl", "pt", "sv"]

    static func resolved(_ choice: String) -> String {
        languages.contains(choice) ? choice : Bundle.main.preferredLocalizations.first ?? "en"
    }

    static var locale: Locale {
        Locale(identifier: resolved(UserDefaults.standard.string(forKey: preference) ?? ""))
    }

    static func voiceLanguage(_ code: String) -> String {
        if code == "characters" || code == "en" { return localized("English Character Voices") }
        return locale.localizedString(forIdentifier: code) ?? code
    }

    static func name(_ code: String) -> String {
        Locale(identifier: code).localizedString(forLanguageCode: code) ?? code
    }

    static func localized(_ key: String, fallback: String? = nil) -> String {
        let code = locale.identifier
        let bundle = Bundle.main.url(forResource: code, withExtension: "lproj").flatMap(Bundle.init(url:)) ?? .main
        return bundle.localizedString(forKey: key, value: fallback.map { localized($0) }, table: nil)
    }

    static func format(_ key: String, _ values: String...) -> String {
        String(format: localized(key), locale: locale, arguments: values)
    }

    static func language(_ pack: LanguagePack) -> String {
        locale.localizedString(forLanguageCode: pack.id == "no" ? "nb" : pack.id) ?? pack.locale
    }

    static func summary(imported: Int) -> String {
        let stock = VoiceCatalog.all
        let languages = Set(stock.map(\.language)).count
        return format("Built-in voices: %1$@. Languages: %2$@.", stock.count.formatted(.number.locale(locale)), languages.formatted(.number.locale(locale)))
            + " " + format("Imported voices: %1$@", imported.formatted(.number.locale(locale))) + "."
    }

    static func installedSummary(_ voices: [VoiceDefinition]) -> String {
        let tags = Set(voices.map(\.locale))
        let names = LanguagePack.catalogue.filter { tags.contains($0.locale) }.map(language)
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        return names.isEmpty ? "" : " " + format("Downloaded languages: %1$@.", names.joined(separator: ", "))
    }
}
