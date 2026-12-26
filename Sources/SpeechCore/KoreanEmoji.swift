import Foundation

enum KoreanEmoji {
    // Unicode CLDR 48 TTS names, matched to Unicode 17 emoji sequences.
    private static let ar = load("ar")
    private static let fi = load("fi")
    private static let hi = load("hi")
    private static let it = load("it")
    private static let ja = load("ja")
    private static let ko = load("ko")
    private static let nl = load("nl")
    private static let no = load("no")
    private static let pl = load("pl")
    private static let sv = load("sv")

    private static func load(_ language: String) -> [String: String] {
        guard let url = Bundle.module.url(forResource: "phonon-\(language)-emoji", withExtension: "tsv"),
              let data = try? String(contentsOf: url, encoding: .utf8) else { return [:] }
        var names = [String: String]()
        for line in data.split(whereSeparator: \.isNewline) {
            let fields = line.split(separator: "\t", maxSplits: 1)
            if fields.count == 2 { names[String(fields[0])] = String(fields[1]) }
        }
        return names
    }

    static func expand(_ text: String, language: String = "ko") -> String {
        guard text.unicodeScalars.contains(where: {
            $0.properties.isEmoji || $0.value == 0xFE0F || $0.value == 0x20E3
        }) else { return text }
        let names: [String: String]
        switch language {
        case "ar": names = ar
        case "fi": names = fi
        case "hi": names = hi
        case "it": names = it
        case "ja": names = ja
        case "ko": names = ko
        case "nl": names = nl
        case "no", "nb": names = no
        case "pl": names = pl
        case "sv": names = sv
        default: return text
        }
        var result = ""
        var afterName = false
        for key in text {
            let name = names[String(key)]
            if (afterName || name != nil), let last = result.last, !last.isWhitespace, !key.isWhitespace {
                result.append(" ")
            }
            result += name ?? String(key)
            afterName = name != nil
        }
        return result
    }
}
