import Foundation

public enum ReadingFallback {
    public struct Run {
        public let text: String
        public let offset: Int
        public let usesFallback: Bool
    }

    struct LanguageSpan {
        let range: NSRange
        let locale: String

        func clipped(to source: NSRange) -> Self? {
            let overlap = NSIntersectionRange(range, source)
            guard overlap.length > 0 else { return nil }
            return .init(range: NSRange(location: overlap.location - source.location, length: overlap.length),
                         locale: locale)
        }
    }

    private static let maxRuns = 32
    private enum Script: String { case arabic, devanagari, japanese, hangul, latin }
    private static let letters = try! NSRegularExpression(
        pattern: #"(?=\p{L})(?:(?<arabic>\p{sc=Arabic})|(?<devanagari>\p{sc=Devanagari})|(?<japanese>[\p{sc=Hiragana}\p{sc=Katakana}\p{sc=Han}])|(?<hangul>\p{sc=Hangul})|(?<latin>\p{sc=Latin}))"#)

    private static func language(_ locale: String) -> String {
        let code = locale.prefix { $0 != "-" && $0 != "_" }.lowercased()
        return code == "nb" ? "no" : code
    }

    private static func script(_ language: String) -> Script {
        switch language {
        case "ar": return .arabic
        case "hi": return .devanagari
        case "ja": return .japanese
        case "ko": return .hangul
        default: return .latin
        }
    }

    public static func supports(primary: String, fallback: String) -> Bool {
        let alternate = language(fallback)
        return !alternate.isEmpty && !language(primary).isEmpty && language(primary) != alternate
    }

    public static func runs(_ text: String, primary: String, fallback: String) -> [Run] {
        runs(text, primary: primary, fallback: fallback, spans: [], rootLocale: nil)
    }

    static func runs(_ text: String, primary: String, fallback: String,
                     spans: [LanguageSpan], rootLocale: String?) -> [Run] {
        let unchanged = [Run(text: text, offset: 0, usesFallback: false)]
        guard supports(primary: primary, fallback: fallback), !text.isEmpty else { return unchanged }
        let alternate = language(fallback)
        let targetScript = script(alternate)
        let distinguishable = script(language(primary)) != targetScript
        let source = text as NSString
        var boundaries: [(offset: Int, usesFallback: Bool)] = []
        var overflow = false
        func usesFallback(_ locale: String?) -> Bool {
            locale.map(language) == alternate
        }
        func split(at offset: Int, to target: Bool) {
            guard !overflow, boundaries.last?.usesFallback != target else { return }
            if boundaries.count == maxRuns { overflow = true; return }
            boundaries.append((offset, target))
        }
        // The request's root locale is a default, not a claim about each word.
        // It can still route an otherwise neutral request such as a number.
        func scan(from start: Int, to end: Int, neutral: Bool) {
            guard start < end, !overflow else { return }
            // A script cannot identify French vs German (or any other languages
            // sharing a script). Use the host's tags, never a short-text guess.
            guard distinguishable else {
                split(at: start, to: usesFallback(rootLocale))
                return
            }
            let range = NSRange(location: start, length: end - start)
            var first = true
            letters.enumerateMatches(in: text, range: range) { match, _, stop in
                guard let match else { return }
                let alternateScript = match.range(withName: targetScript.rawValue).location != NSNotFound
                split(at: first ? start : match.range.location, to: alternateScript)
                first = false
                if overflow { stop.pointee = true }
            }
            if first { split(at: start, to: neutral) }
        }
        var position = 0
        for span in spans {
            if overflow { return unchanged }
            let target = usesFallback(span.locale)
            scan(from: position, to: span.range.location, neutral: boundaries.last?.usesFallback ?? target)
            split(at: span.range.location, to: target)
            position = NSMaxRange(span.range)
        }
        scan(from: position, to: source.length, neutral: boundaries.last?.usesFallback ?? usesFallback(rootLocale))
        guard !overflow else { return unchanged }
        return boundaries.enumerated().map { index, boundary in
            let end = index + 1 < boundaries.count ? boundaries[index + 1].offset : source.length
            let range = NSRange(location: boundary.offset, length: end - boundary.offset)
            return Run(text: source.substring(with: range), offset: boundary.offset, usesFallback: boundary.usesFallback)
        }
    }
}
