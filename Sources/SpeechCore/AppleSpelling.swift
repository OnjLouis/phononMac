import Foundation

enum AppleSpelling {
    private static let control = try! NSRegularExpression(
        pattern: #"(?<!\S)([\[(]?)ctrl([\])]?[.,;:!?]?)(?!\S|\s*\+)"#,
        options: .caseInsensitive)

    static func text(_ text: String, spellOut: [NSRange], language: String, voiceLocale: String?) -> String {
        let target = NSMutableString(string: text)
        for range in spellOut.reversed() {
            guard let span = Range(range, in: text) else { continue }
            let value = text[span].filter { !$0.isWhitespace }.map { key in
                prompt(key, language: language, voiceLocale: voiceLocale) ?? String(key)
            }.joined(separator: " ")
            target.replaceCharacters(in: range, with: value)
        }
        if language == "en" {
            control.replaceMatches(in: target, range: NSRange(location: 0, length: target.length),
                                   withTemplate: "$1Control$2")
        }
        return target as String
    }

    private static func prompt(_ key: Character, language: String, voiceLocale: String?) -> String? {
        if key.unicodeScalars.count == 1, key.unicodeScalars.first?.properties.numericType == .decimal,
           let digit = key.wholeNumberValue, let glyph = String(digit).first {
            return SpellingData.prompts[language]?[glyph]
        }
        guard key.isLetter else { return nil }
        let normalized = String(key).precomposedStringWithCompatibilityMapping.lowercased()
        guard normalized.count == 1, let glyph = normalized.first else { return nil }
        if language == "en", glyph == "z", voiceLocale?.replacingOccurrences(of: "_", with: "-").lowercased() == "en-us" {
            return "zee!"
        }
        return SpellingData.prompts[language]?[glyph]
    }
}
