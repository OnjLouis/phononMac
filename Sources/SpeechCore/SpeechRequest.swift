import Foundation

public struct SpeechRequest {
    public static let ignoreSystemPitchKey = "ignoreSystemPitch"
    public static let volumeBoostKey = "volumeBoost"

    public var text = ""
    public var rate: Float = 1
    public var pitch: Float = 1
    public var volume: Float = 1
    public var volumeBoost = false
    public var pauseLength: PauseLength = .unchanged
    public fileprivate(set) var hasLeadingBreak = false
    fileprivate var spellOut: [NSRange] = []
    fileprivate var hasExplicitInterpretation = false
    fileprivate var allowsIsolatedEnglishDigit = true
    fileprivate var parsedParts: [SpeechPart]?
    fileprivate var trimmedStart = 0
    fileprivate var languageSpans: [ReadingFallback.LanguageSpan] = []
    fileprivate var rootLocale: String?
    public var parts: [SpeechPart] {
        parsedParts ?? (text.isEmpty ? [] : [.speech(text, sourceOffset: trimmedStart)])
    }

    public func needsPhraseRendering(readingFallback: Bool) -> Bool {
        parsedParts != nil || readingFallback
    }

    public init(text: String = "") { self.text = text }

    public func withPauseLength(_ length: PauseLength) -> Self {
        var copy = self
        copy.pauseLength = length
        return copy
    }

    public func withSystemPitchPreference(_ defaults: UserDefaults?) -> Self {
        guard defaults?.bool(forKey: Self.ignoreSystemPitchKey) == true else { return self }
        var copy = self
        copy.pitch = 1
        return copy
    }

    public func withVolumeBoostPreference(_ defaults: UserDefaults?) -> Self {
        var copy = self
        copy.volumeBoost = defaults?.bool(forKey: Self.volumeBoostKey) ?? false
        return copy
    }

    public static func parse(_ ssml: String) throws -> SpeechRequest {
        let delegate = RequestParser()
        let parser = XMLParser(data: Data(ssml.utf8))
        parser.shouldResolveExternalEntities = false
        parser.externalEntityResolvingPolicy = .never
        parser.delegate = delegate
        guard parser.parse() else { throw parser.parserError ?? RequestError.invalidMarkup }
        return delegate.finish()
    }

    func synthesisText(language: String, voiceLocale: String? = nil, importedVoice: Bool = false) -> String {
        var text = self.text
        if language == "en", allowsIsolatedEnglishDigit, spellOut.isEmpty,
           let prompt = AppleSpelling.isolatedEnglishDigit(text) {
            return prompt
        }
        if importedVoice, language == "en", !hasExplicitInterpretation, spellOut.isEmpty,
           let spoken = StatusNumbers.importedEnglish(text, voiceLocale: voiceLocale) {
            return spoken
        }
        if !hasExplicitInterpretation {
            text = StatusNumbers.clockFieldFragment(text) ?? text
            if let spoken = StatusNumbers.prompt(text, language: language, voiceLocale: voiceLocale) {
                return spoken
            }
        }
        return AppleSpelling.text(text, spellOut: spellOut, language: language, voiceLocale: voiceLocale)
    }

    public func readingRuns(_ phrase: String, sourceOffset: Int, primary: String, fallback: String) -> [ReadingFallback.Run] {
        let range = NSRange(location: sourceOffset, length: phrase.utf16.count)
        return ReadingFallback.runs(phrase, primary: primary, fallback: fallback,
                                   spans: languageSpans.compactMap { $0.clipped(to: range) }, rootLocale: rootLocale)
    }

    public func speechPart(_ phrase: String, sourceOffset: Int) -> Self {
        if parsedParts == nil && sourceOffset == trimmedStart && phrase == text { return self }
        var copy = self
        let start = sourceOffset - trimmedStart
        let range = NSRange(location: start, length: phrase.utf16.count)
        copy.spellOut = spellOut.compactMap {
            let overlap = NSIntersectionRange($0, range)
            return overlap.length > 0 ? NSRange(location: overlap.location - start, length: overlap.length) : nil
        }
        copy.text = phrase
        copy.languageSpans = languageSpans.compactMap {
            $0.clipped(to: NSRange(location: sourceOffset, length: range.length))
        }
        copy.parsedParts = nil
        copy.trimmedStart = 0
        copy.hasLeadingBreak = false
        return copy
    }
}

public enum RequestError: Error { case invalidMarkup, modelUnavailable }

private final class RequestParser: NSObject, XMLParserDelegate {
    var request = SpeechRequest()
    private let boundaries = Set(["voice", "lang", "p", "s", "paragraph", "sentence", "break"])
    private var sayAs: [Int?] = []
    private var pauses = SSMLPausePlan()
    private var inlineLocales: [String?] = []

    func finish() -> SpeechRequest {
        let text = request.text
        let first = (text as NSString).rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.inverted)
        let leading = first.location == NSNotFound ? text.utf16.count : first.location
        request.trimmedStart = leading
        if !pauses.isEmpty { request.parsedParts = pauses.parts(in: text) }
        request.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let limit = leading + request.text.utf16.count
        request.spellOut = request.spellOut.compactMap { range in
            let start = max(range.location, leading)
            let end = min(NSMaxRange(range), limit)
            return start < end ? NSRange(location: start - leading, length: end - start) : nil
        }
        return request
    }
    private func boundary() {
        if !request.text.isEmpty, request.text.last?.isWhitespace == false { append(" ") }
    }

    private func append(_ text: String) {
        if let locale = inlineLocales.last ?? nil, !text.isEmpty {
            let start = request.text.utf16.count
            let length = text.utf16.count
            if let last = request.languageSpans.last, last.locale == locale, NSMaxRange(last.range) == start {
                request.languageSpans[request.languageSpans.count - 1] =
                    .init(range: NSRange(location: last.range.location, length: last.range.length + length), locale: locale)
            } else {
                request.languageSpans.append(.init(range: NSRange(location: start, length: length), locale: locale))
            }
        }
        request.text += text
    }

    func parser(_ parser: XMLParser, didStartElement element: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String]) {
        let tag = element.lowercased()
        if tag == "say-as" {
            request.hasExplicitInterpretation = true
            let mode = attributes["interpret-as"]?.lowercased()
            if mode != "cardinal" { request.allowsIsolatedEnglishDigit = false }
            let spell = (mode == "characters" || mode == "spell-out") && !sayAs.contains(where: { $0 != nil })
            sayAs.append(spell ? request.text.utf16.count : nil)
        }
        if tag == "break" {
            pauses.add(after: request.text, attributes: attributes)
            if request.text.allSatisfy(\.isWhitespace) { request.hasLeadingBreak = true }
        }
        if boundaries.contains(tag) { boundary() }
        let tagged = attributes["xml:lang"]
        if inlineLocales.isEmpty {
            request.rootLocale = tagged
            inlineLocales.append(nil)
        } else {
            inlineLocales.append(tagged ?? (inlineLocales.last ?? nil))
        }
        guard tag == "prosody" else { return }
        if let value = attributes["rate"], let n = number(value) {
            request.rate = max(0.5, min(3, n / (value.contains("%") ? 100 : 1)))
        }
        if let value = attributes["pitch"], let n = number(value) {
            request.pitch = max(0.5, min(2, value.contains("st") ? pow(2, n / 12) :
                (value.hasPrefix("+") || value.hasPrefix("-") ? 1 + n / 100 : n / 50)))
        }
        if let value = attributes["volume"] {
            if value == "silent" { request.volume = 0 }
            else if let n = number(value) {
                request.volume = max(0, min(1, value.lowercased().contains("db") ? pow(10, n / 20) : n / 100))
            }
        }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { append(string) }
    func parser(_ parser: XMLParser, didEndElement element: String, namespaceURI: String?, qualifiedName: String?) {
        let tag = element.lowercased()
        if tag == "say-as", !sayAs.isEmpty, let start = sayAs.removeLast() {
            request.spellOut.append(NSRange(location: start, length: request.text.utf16.count - start))
        }
        if boundaries.contains(tag) { boundary() }
        _ = inlineLocales.popLast()
    }
    private func number(_ value: String) -> Float? {
        Float(value.filter { $0.isNumber || ".+-".contains($0) })
    }
}
