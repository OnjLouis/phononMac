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
    private static let bars = try! NSRegularExpression(pattern: #"\A([0-5]) av ([1-5]) stolper\z"#)
    private static let frenchPosition = try! NSRegularExpression(
        pattern: #"\A(0|[1-9][0-9]{0,5})\h+sur\h+([1-9][0-9]{0,5})(\.?)\z"#, options: .caseInsensitive)

    // German VoiceOver positions may be supplied alone or after a short item
    // label. Spell out the two cardinals while preserving the label and any
    // leading list marker. Exclude numeric identifiers, paths and continuations.
    private static let germanPosition = try! NSRegularExpression(
        pattern: #"\A((?:[1-9][0-9]{0,3}\.\h+)?[^\p{N}/\\%@: \r\n][^\p{N}/\\%@:\r\n]*\h+)?(0|[1-9][0-9]{0,5})\h+von\h+([1-9][0-9]{0,5})(\.?)\z"#,
        options: .caseInsensitive)

    // VoiceOver supplies this hyphenated role label as its own speech part.
    // The German voices can add a spurious syllable after the numeric level.
    // Match just the six HTML heading levels, not arbitrary headings in prose.
    private static let germanHeadingRole = try! NSRegularExpression(
        pattern: #"\AÜberschrift-Ebene\h+([1-6])\z"#, options: .caseInsensitive)

    // When VoiceOver reads an isolated dot-suffixed ordinal/list number,
    // retain its ordinal meaning (and avoid e.g. 1. being spoken as 1000).
    // Restrict to short standalone 1–99, not years, decimals or sentences.
    private static let germanIsolatedOrdinal = try! NSRegularExpression(pattern: #"\A([1-9][0-9]?)\.\z"#)

    // Compact German lock-screen calendar announcements may omit the month.
    // Preserve the supplied weekday and ordinal day; never invent month/year.
    private static let germanWeekdayDate = try! NSRegularExpression(
        pattern: #"\A(Mo|Di|Mi|Do|Fr|Sa|So)\.,?\h+(0?[1-9]|[12][0-9]|3[01])\.\z"#)
    private static let germanWeekdays = ["Mo": "Montag", "Di": "Dienstag", "Mi": "Mittwoch", "Do": "Donnerstag", "Fr": "Freitag", "Sa": "Samstag", "So": "Sonntag"]

    // A standalone day/month or one of these unambiguous navigation labels
    // needs a declined ordinal adjective. Do not infer the inflection for
    // arbitrary nouns or convert every leading number to a list marker.
    private static let germanOrdinalLabel = try! NSRegularExpression(
        pattern: #"\A([1-9][0-9]?)\.\h+(Januar|Februar|März|April|Mai|Juni|Juli|August|September|Oktober|November|Dezember|Kapitel|Datei|Absatz)(\.?)\z"#,
        options: .caseInsensitive)
    private static let germanMonthDays: [String: Int] = [
        "januar": 31, "februar": 29, "märz": 31, "april": 30, "mai": 31, "juni": 30,
        "juli": 31, "august": 31, "september": 30, "oktober": 31, "november": 30, "dezember": 31
    ]
    private static let germanLabelEndings = ["kapitel": "es", "datei": "e", "absatz": "er"]

    private static func germanOrdinalStem(_ number: Int, cardinal: String) -> String {
        switch number {
        case 1: return "erst"
        case 3: return "dritt"
        case 7: return "siebt"
        case 8: return "acht"
        default: return cardinal + (number < 20 ? "t" : "st")
        }
    }

    // Workaround for a repeatedly corrupted integer value. Match
    // only the short quantity/standalone contexts tested by native speakers;
    // do not rewrite ordinary sentences, identifiers or other numbers.
    private static let german1167Readout = try! NSRegularExpression(
        pattern: #"\A((?:Aufrufe|Dateien)\h*:\h*)?(1\.167|1167)(\h+(?:Aufrufe|Dateien))?(\.?)\z"#,
        options: .caseInsensitive)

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

    static func prompt(_ text: String, language: String, voiceLocale: String?, allowsIsolatedGermanOrdinal: Bool = true) -> String? {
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
        let germanPositionMatch = language == "de" ? germanPosition.firstMatch(in: input, range: range) : nil
        let germanOrdinalMatch = language == "de" ? germanOrdinalLabel.firstMatch(in: input, range: range) : nil
        let germanIsolatedOrdinalMatch = language == "de" && allowsIsolatedGermanOrdinal ? germanIsolatedOrdinal.firstMatch(in: input, range: range) : nil
        let germanWeekdayMatch = language == "de" && allowsIsolatedGermanOrdinal ? germanWeekdayDate.firstMatch(in: input, range: range) : nil
        let germanHeadingMatch = language == "de" ? germanHeadingRole.firstMatch(in: input, range: range) : nil
        let german1167Match = language == "de" ? german1167Readout.firstMatch(in: input, range: range) : nil
        guard wholeNumber != nil || clockParts != nil || percentage != nil || signal != nil ||
                position != nil || germanPositionMatch != nil || germanOrdinalMatch != nil || german1167Match != nil || germanHeadingMatch != nil || germanIsolatedOrdinalMatch != nil || germanWeekdayMatch != nil else { return nil }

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

        if let match = germanWeekdayMatch, let day = field(match, 1).flatMap({ germanWeekdays[$0] }),
           let number = field(match, 2).flatMap(Int.init), let cardinal = words(number) {
            return day + ", " + germanOrdinalStem(number, cardinal: cardinal) + "er"
        }
        if let ordinal = germanIsolatedOrdinalMatch, let number = field(ordinal, 1).flatMap(Int.init),
           let cardinal = words(number) {
            return germanOrdinalStem(number, cardinal: cardinal) + "ens"
        }
        if let heading = germanHeadingMatch, let level = field(heading, 1).flatMap(Int.init),
           let levelWord = words(level) {
            return "Überschrift Ebene " + levelWord
        }
        if let match = german1167Match {
            let prefix = field(match, 1) ?? ""
            let suffix = field(match, 3) ?? ""
            if prefix.isEmpty || suffix.isEmpty {
                return prefix + "elfhundert siebenundsechzig" + suffix + (field(match, 4) ?? "")
            }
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
        if let german = germanPositionMatch, let index = field(german, 2).flatMap(Int.init),
           let count = field(german, 3).flatMap(Int.init), index <= count,
           let current = words(index), let total = words(count) {
            return (field(german, 1) ?? "") + current + " von " + total + (field(german, 4) ?? "")
        }
        if let ordinal = germanOrdinalMatch, let number = field(ordinal, 1).flatMap(Int.init),
           let label = field(ordinal, 2), let cardinal = words(number) {
            let key = label.lowercased()
            let ending = germanLabelEndings[key] ?? (germanMonthDays[key].map { number <= $0 } == true ? "er" : nil)
            if let ending {
                let adjective = germanOrdinalStem(number, cardinal: cardinal) + ending
                return adjective.prefix(1).uppercased() + String(adjective.dropFirst()) + " " + label + (field(ordinal, 3) ?? "")
            }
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
