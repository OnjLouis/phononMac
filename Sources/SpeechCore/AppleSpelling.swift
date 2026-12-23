import Foundation

enum AppleSpelling {
    private static let arabicLetterNames: [Character: String] = [
        "\u{0621}": "\u{0647}\u{064E}\u{0645}\u{0652}\u{0632}\u{064E}\u{0629} \u{0639}\u{064E}\u{0644}\u{064E}\u{0649} \u{0627}\u{0644}\u{0633}\u{0651}\u{064E}\u{0637}\u{0652}\u{0631}!",
        "\u{0623}": "\u{0647}\u{064E}\u{0645}\u{0652}\u{0632}\u{064E}\u{0629} \u{0641}\u{064E}\u{0648}\u{0652}\u{0642}\u{064E} \u{0627}\u{0644}\u{0623}\u{064E}\u{0644}\u{0650}\u{0641}!",
        "\u{0629}": "\u{062A}\u{064E}\u{0627}\u{0621}\u{0652} \u{0645}\u{064E}\u{0631}\u{0652}\u{0628}\u{064F}\u{0648}\u{0637}\u{064E}\u{0629}!",
        "\u{0649}": "\u{0623}\u{064E}\u{0644}\u{0650}\u{0641}\u{0652} \u{0645}\u{064E}\u{0642}\u{0652}\u{0635}\u{064F}\u{0648}\u{0631}\u{064E}\u{0629}!",
    ]
    private static let control = try! NSRegularExpression(
        pattern: #"(?<!\S)([\[(]?)ctrl([\])]?[.,;:!?]?)(?!\S|\s*\+)"#,
        options: .caseInsensitive)

    static func isolatedEnglishDigit(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == 1, let digit = trimmed.first,
              digit.unicodeScalars.count == 1,
              digit.unicodeScalars.first?.properties.numericType == .decimal else { return nil }
        return prompt(digit, language: "en", voiceLocale: nil)
    }

    static func text(_ text: String, spellOut: [NSRange], language: String, voiceLocale: String?) -> String {
        // Typing echo can send just the character, without a say-as tag.
        if language == "ar", spellOut.isEmpty, let glyph = text.first,
           let name = arabicLetterNames[glyph], text == String(glyph) {
            return name
        }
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
        if language == "ar", let name = arabicLetterNames[glyph] { return name }
        if language == "en", glyph == "z", voiceLocale?.replacingOccurrences(of: "_", with: "-").lowercased() == "en-us" {
            return "zee!"
        }
        return SpellingData.prompts[language]?[glyph]
    }
}
