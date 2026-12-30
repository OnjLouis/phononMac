import Foundation

enum StatusNumbers {
    private struct Language {
        let locale: String
        let percent: String
        let separator: String

        init(_ locale: String, _ percent: String, separator: String = " ") {
            self.locale = locale
            self.percent = percent
            self.separator = separator
        }
    }

    // English already has a regional runtime rule. Use the selected voice's
    // locale for short non-English announcements, not the phone's UI locale.
    private static let languages: [String: Language] = [
        "ar": Language("ar", "\u{0628}\u{0627}\u{0644}\u{0645}\u{0626}\u{0629}"),
        "de": Language("de-DE", "Prozent"),
        "es": Language("es-ES", "por ciento"),
        "fi": Language("fi-FI", "prosenttia"),
        "fr": Language("fr-FR", "pour cent"),
        "hi": Language("hi-IN", "\u{092A}\u{094D}\u{0930}\u{0924}\u{093F}\u{0936}\u{0924}"),
        "it": Language("it-IT", "per cento"),
        "ja": Language("ja-JP", "\u{30D1}\u{30FC}\u{30BB}\u{30F3}\u{30C8}", separator: ""),
        "ko": Language("ko-KR", "\u{D37C}\u{C13C}\u{D2B8}"),
        "nl": Language("nl-NL", "procent"),
        "no": Language("nb-NO", "prosent"),
        "pl": Language("pl-PL", "procent"),
        "pt": Language("pt-PT", "por cento"),
        "sv": Language("sv-SE", "procent"),
    ]
    private static let cardinal = try! NSRegularExpression(pattern: #"\A(?:0|[1-9][0-9]{0,3})\z"#)
    private static let clock = try! NSRegularExpression(pattern: #"\A([01]?[0-9]|2[0-3]):([0-5][0-9])(?::([0-5][0-9]))?\z"#)
    private static let percent = try! NSRegularExpression(pattern: #"\A([^\p{N}/\\%@:\r\n]{1,48}[:,]\s*)?([0-9]{1,3})\s*(\S.*?)\z"#)
    private static let importedClock = try! NSRegularExpression(
        pattern: #"^(1[0-2]|0?[1-9]):([0-5][0-9])( ?[AaPp]\.?[Mm]\.?)?([.,!?])?$"#)
    private static let importedPercent = try! NSRegularExpression(
        pattern: #"^([A-Za-z][A-Za-z ]{0,30}[:,]? )?([0-9]{1,3}) ?%([.,!?])?$"#)
    private static let bars = try! NSRegularExpression(pattern: #"\A([0-5]) av ([1-5]) stolper\z"#)
    private static let frenchPosition = try! NSRegularExpression(
        pattern: #"\A(0|[1-9][0-9]{0,5})\h+sur\h+([1-9][0-9]{0,5})(\.?)\z"#, options: .caseInsensitive)

    static func clockFieldFragment(_ text: String) -> String? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.utf8.count == 3 else { return nil }
        let digits: Substring
        if text.first == ":" { digits = text.dropFirst() }
        else if text.last == ":" { digits = text.dropLast() }
        else { return nil }
        // Word navigation can attach a clock separator to an isolated field.
        guard digits.allSatisfy({ $0.isASCII && $0.isNumber }),
              let number = Int(digits), number < 60 else { return nil }
        return String(digits)
    }

    // Imported voices garble these short chunks when raw digits reach the model.
    // Hours 0 and 13 to 23 stay with the engine, which already reads them.
    static func importedEnglish(_ text: String, voiceLocale: String?) -> String? {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let range = NSRange(input.startIndex..., in: input)
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: voiceLocale?.replacingOccurrences(of: "_", with: "-").lowercased() == "en-gb"
            ? "en-GB" : "en-US")
        formatter.numberStyle = .spellOut

        func words(_ number: Int) -> String? {
            formatter.string(from: NSNumber(value: number))?
                .replacingOccurrences(of: "\u{00AD}", with: "")
                .replacingOccurrences(of: "\u{200B}", with: "")
        }
        func field(_ match: NSTextCheckingResult, _ index: Int) -> String? {
            Range(match.range(at: index), in: input).map { String(input[$0]) }
        }

        if let match = importedClock.firstMatch(in: input, range: range),
           let hour = field(match, 1).flatMap(Int.init), let minute = field(match, 2).flatMap(Int.init),
           let h = words(hour), let m = words(minute) {
            let period = field(match, 3).map { " " + $0.trimmingCharacters(in: .whitespaces) }
            let minutes: String
            switch minute {
            case 0: minutes = period == nil ? " o'clock" : ""
            case 1...9: minutes = " oh " + m
            default: minutes = " " + m
            }
            return h + minutes + (period ?? "") + (field(match, 4) ?? "")
        }
        if let match = importedPercent.firstMatch(in: input, range: range),
           let number = field(match, 2).flatMap(Int.init), number <= 100, let amount = words(number) {
            return (field(match, 1) ?? "") + amount + " percent" + (field(match, 3) ?? "")
        }
        return nil
    }

    static func prompt(_ text: String, language: String, voiceLocale: String?) -> String? {
        guard let profile = languages[language], text.utf16.count <= 96,
              text.unicodeScalars.contains(where: { $0.properties.numericType == .decimal }) else { return nil }
        let input = text.unicodeScalars.map { scalar -> String in
            if scalar.properties.numericType == .decimal, let value = Character(String(scalar)).wholeNumberValue {
                return String(value)
            }
            if [0x061C, 0x200E, 0x200F].contains(scalar.value) { return "" }
            return String(scalar)
        }.joined().trimmingCharacters(in: .whitespaces)
        let range = NSRange(input.startIndex..., in: input)
        // Match the whole speech chunk. Do not reinterpret numbers inside
        // filenames, version strings, dates, addresses or ordinary prose.
        let clockParts = clock.firstMatch(in: input, range: range)
        let percentage = percent.firstMatch(in: input, range: range)
        let signal = language == "no" ? bars.firstMatch(in: input, range: range) : nil
        let wholeNumber = cardinal.firstMatch(in: input, range: range) != nil ? Int(input) : nil
        let position = language == "fr" ? frenchPosition.firstMatch(in: input, range: range) : nil
        guard wholeNumber != nil || clockParts != nil || percentage != nil || signal != nil || position != nil else { return nil }

        let requestedLocale = voiceLocale?.replacingOccurrences(of: "_", with: "-")
        let primary = requestedLocale?.split(separator: "-").first?.lowercased()
        let locale = (primary == language && language != "no") || (language == "no" && primary == "nb")
            ? requestedLocale ?? profile.locale : profile.locale
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: locale)
        formatter.numberStyle = .spellOut

        func words(_ number: Int) -> String? {
            formatter.string(from: NSNumber(value: number))?
                .replacingOccurrences(of: "\u{00AD}", with: "")
                .replacingOccurrences(of: "\u{200B}", with: "")
        }
        func field(_ match: NSTextCheckingResult, _ index: Int) -> String? {
            guard let part = Range(match.range(at: index), in: input) else { return nil }
            return String(input[part])
        }

        if let wholeNumber { return words(wholeNumber) }
        if let position, let index = field(position, 1).flatMap(Int.init),
           let count = field(position, 2).flatMap(Int.init), index <= count,
           let current = words(index), let total = words(count) {
            // Keep short positions continuous. A boundary between long cardinals
            // helps voices that swallow "sur" or repeat part of the total.
            let join = index >= 100 ? ", sur " : " sur "
            return (current + join + total).replacingOccurrences(of: "-et-", with: " et ")
                + (field(position, 3) ?? "")
        }
        if let signal, let level = field(signal, 1).flatMap(Int.init), let max = field(signal, 2).flatMap(Int.init),
           level <= max, let current = words(level), let total = words(max) {
            return "\(current) av \(total) stolper"
        }
        if let percentage, let raw = field(percentage, 2), let number = Int(raw), number <= 100,
           let suffix = field(percentage, 3),
           ["%", "\u{066A}", "\u{FF05}", profile.percent.lowercased()].contains(suffix.lowercased()),
           let amount = words(number) {
            return (field(percentage, 1) ?? "") + amount + profile.separator + profile.percent
        }
        guard let clockParts, let hour = field(clockParts, 1).flatMap(Int.init),
              let minute = field(clockParts, 2).flatMap(Int.init),
              let h = words(hour), let m = words(minute), let zero = words(0) else { return nil }
        let seconds = field(clockParts, 3).flatMap(Int.init)
        if language == "ja" {
            let suffix = seconds.flatMap(words).map { $0 + "\u{79D2}" } ?? ""
            return h + "\u{6642}" + m + "\u{5206}" + suffix
        }
        if language == "ko" {
            let suffix = seconds.flatMap(words).map { " " + $0 + " \u{CD08}" } ?? ""
            return h + " \u{C2DC} " + m + " \u{BD84}" + suffix
        }
        let spokenSeconds = seconds.flatMap { value in
            words(value).map { " " + (value < 10 ? zero + " " : "") + $0 }
        } ?? ""
        return h + " " + (minute < 10 ? zero + " " : "") + m + spokenSeconds
    }
}
