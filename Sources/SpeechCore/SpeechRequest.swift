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
    fileprivate var isWholeUtterance = true
    fileprivate var parsedParts: [SpeechPart]?
    fileprivate var germanFirstListItemPrompt: String?
    fileprivate var germanSelectedWordPrompt: String?
    fileprivate var germanSelectionEligible = false
    fileprivate var germanContextLabel: String?
    fileprivate var germanContextLabelPrompt: String?
    fileprivate var germanCaretWordPrompts: [Int: String] = [:]
    fileprivate var germanPunctuationCue: (text: String, offset: Int)?
    fileprivate var anonymousVoiceSpans: [NSRange] = []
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

    func synthesisText(language: String, voiceLocale: String? = nil, allowsJetteCandidates: Bool = false) -> String {
        var text = self.text
        if language == "en", allowsIsolatedEnglishDigit, spellOut.isEmpty,
           let prompt = AppleSpelling.isolatedEnglishDigit(text) {
            return prompt
        }
        if !hasExplicitInterpretation {
            text = StatusNumbers.clockFieldFragment(text) ?? text
            if let spoken = StatusNumbers.prompt(text, language: language, voiceLocale: voiceLocale,
                                                allowsIsolatedGermanOrdinal: isWholeUtterance) {
                return spoken
            }
            if language == "de" {
                if let spoken = (allowsJetteCandidates ? germanContextLabelPrompt : nil) ?? germanFirstListItemPrompt ?? germanSelectedWordPrompt ?? ((isWholeUtterance || (allowsJetteCandidates && germanSelectionEligible)) ? GermanPronunciation.isolatedPrompt(text, allowsJetteCandidates: allowsJetteCandidates) : nil) {
                    return spoken
                }
            }
        }
        return AppleSpelling.text(text, spellOut: spellOut, language: language, voiceLocale: voiceLocale)
    }

    // VoiceOver can pass a complete annotated line as one request. Preserve
    // the original source text and offsets; render only a known complete
    // lexical label before a spaced dash as its own short phrase. The native
    // normalizer already drops that dash; replace its lost boundary by the
    // same short 60 ms pause used by VoiceOver list/heading structure.
    // Leave unrelated breaks, explicit spelling and non-German tagged spans alone.
    // Actual typed-word echo has two contiguous anonymous voice tags without
    // a break: the word and the spoken closing-bracket cue. Keep this explicit
    // source boundary distinct from ordinary literal text about brackets.
    private static let germanEchoWord = try! NSRegularExpression(pattern: #"\A[\p{L}\p{M}][\p{L}\p{M}-]{0,80}\z"#)
    // Only observed input-echo cue names belong to this set. The shared
    // implementation can be tested with other candidates before promoting them.
    private static let validatedGermanEchoCues: Set<String> = [
        "rechte Klammer", "linke eckige Klammer", "rechte eckige Klammer",
        "linke geschweifte Klammer", "rechte geschweifte Klammer", "Fragezeichen",
        "Punkt", "Komma", "Doppelpunkt", "Semikolon", "Unterstrich", "Bindestrich",
        "Halbgeviertstrich", "Geviertstrich"
    ]
    // The real opening-square-bracket echo included the literal '[' in the
    // word tag and the spoken cue in the next tag. Retain the source text,
    // but do not synthesize the same punctuation twice.
    private static let validatedRedundantEchoSymbols = ["linke eckige Klammer": "["]
    private func germanPunctuationParts(allowedCues: Set<String>) -> (String, [SpeechPart])? {
        guard parsedParts == nil, anonymousVoiceSpans.count == 2 else { return nil }
        let source = text as NSString
        let whitespace = CharacterSet.whitespaces
        // Determine the word and cue from the markup spans, not from a guessed
        // delimiter in text. This also handles a known multi-word lexical label.
        func trimmedSpan(_ raw: NSRange) -> NSRange? {
            let local = NSRange(location: raw.location - trimmedStart, length: raw.length)
            guard local.location >= 0, NSMaxRange(local) <= source.length else { return nil }
            let segment = source.substring(with: local) as NSString
            let first = segment.rangeOfCharacter(from: whitespace.inverted)
            let last = segment.rangeOfCharacter(from: whitespace.inverted, options: .backwards)
            guard first.location != NSNotFound, last.location != NSNotFound else { return nil }
            return NSRange(location: local.location + first.location, length: NSMaxRange(last) - first.location)
        }
        guard let head = trimmedSpan(anonymousVoiceSpans[0]),
              let cue = trimmedSpan(anonymousVoiceSpans[1]),
              head.location == 0, NSMaxRange(cue) == source.length,
              NSMaxRange(head) < cue.location,
              NSMaxRange(anonymousVoiceSpans[0]) <= anonymousVoiceSpans[1].location,
              source.substring(with: NSRange(location: NSMaxRange(head), length: cue.location - NSMaxRange(head))).unicodeScalars.allSatisfy({ whitespace.contains($0) }) else { return nil }
        let cueText = source.substring(with: cue)
        guard allowedCues.contains(cueText) else { return nil }
        var word = source.substring(with: head)
        if let symbol = Self.validatedRedundantEchoSymbols[cueText],
           word.hasSuffix(symbol) {
            word = String(word.dropLast(symbol.count)).trimmingCharacters(in: whitespace)
        }
        guard GermanPronunciation.contextLabelPrompt(word) != nil ||
              Self.germanEchoWord.firstMatch(in: word, range: NSRange(word.startIndex..., in: word)) != nil else { return nil }
        return (word, [.speech(word, sourceOffset: trimmedStart + head.location),
                       .silence(60),
                       .speech(cueText, sourceOffset: trimmedStart + cue.location)])
    }

    // VoiceOver can append a caret-position announcement to selection feedback.
    // The full phrase was copied directly from VoiceOver by a native tester.
    // Preserve all role, line and caret text; isolate only the known lexical
    // word or words, at their original offsets, and retain every existing pause.
    private static let germanCaretDeselection = try! NSRegularExpression(pattern: #"\A([^\r\n]{1,120}?)\s+nicht ausgewählt\s+Zeile\h+[1-9][0-9]{0,5}\s+Einfügemarke am Wortende von:\h+([^\r\n]{1,120})\z"#, options: .caseInsensitive)
    private func germanCaretDeselectionParts() -> (parts: [SpeechPart], prompts: [Int: String])? {
        guard !anonymousVoiceSpans.isEmpty, text.utf16.count <= 350,
              let match = Self.germanCaretDeselection.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        let source = text as NSString
        var ranges: [(NSRange, String)] = []
        for index in [1, 2] {
            let range = match.range(at: index)
            if let prompt = GermanPronunciation.caretLexicalPrompt(source.substring(with: range)) {
                ranges.append((NSRange(location: trimmedStart + range.location, length: range.length), prompt))
            }
        }
        guard !ranges.isEmpty else { return nil }
        var result: [SpeechPart] = []
        var prompts: [Int: String] = [:]
        for part in parts {
            guard case .speech(let phrase, let offset) = part else { result.append(part); continue }
            let partRange = NSRange(location: offset, length: phrase.utf16.count)
            let overlap = ranges.filter { NSIntersectionRange($0.0, partRange).length > 0 }
            guard !overlap.isEmpty else { result.append(part); continue }
            // Do not change text split across a language or existing pause.
            guard overlap.allSatisfy({ NSIntersectionRange($0.0, partRange) == $0.0 }) else { return nil }
            let fragment = phrase as NSString
            var cursor = 0
            var segments: [SpeechPart] = []
            func append(_ start: Int, _ end: Int, corrected: String? = nil) {
                guard end > start else { return }
                let raw = fragment.substring(with: NSRange(location: start, length: end - start)) as NSString
                let first = raw.rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.inverted)
                guard first.location != NSNotFound else { return }
                let piece = (raw as String).trimmingCharacters(in: .whitespacesAndNewlines)
                let position = offset + start + first.location
                if !segments.isEmpty { segments.append(.silence(60)) }
                segments.append(.speech(piece, sourceOffset: position))
                if let corrected { prompts[position] = corrected }
            }
            for (range, correction) in overlap {
                let local = range.location - offset
                append(cursor, local)
                append(local, local + range.length, corrected: correction)
                cursor = local + range.length
            }
            append(cursor, fragment.length)
            result.append(contentsOf: segments)
        }
        guard prompts.count == ranges.count else { return nil }
        return (result, prompts)
    }

    private static let germanLabelBoundary = try! NSRegularExpression(pattern: #"\A([^\r\n]+?)\h+[–—]\h+([^\r\n]+)\z"#)
    public func withGermanLabelBoundary(language: String, allowsJetteCandidates: Bool) -> Self {
        withGermanLabelBoundary(language: language, allowsJetteCandidates: allowsJetteCandidates, echoCues: Self.validatedGermanEchoCues)
    }

    // Internal overload permits synthetic candidate checks without enabling
    // unverified cues in the production path.
    func withGermanLabelBoundary(language: String, allowsJetteCandidates: Bool, echoCues: Set<String>) -> Self {
        func german(_ locale: String) -> Bool {
            locale.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first == "de"
        }
        guard language == "de", allowsJetteCandidates, isWholeUtterance,
              !hasExplicitInterpretation, spellOut.isEmpty,
              rootLocale.map(german) ?? true, languageSpans.allSatisfy({ german($0.locale) }) else { return self }
        if let caret = germanCaretDeselectionParts() {
            var copy = self
            copy.germanCaretWordPrompts = caret.prompts
            copy.parsedParts = caret.parts
            return copy
        }
        if let (word, parts) = germanPunctuationParts(allowedCues: echoCues) {
            var copy = self
            copy.germanContextLabel = word
            if case .speech(let cue, let offset)? = parts.last {
                copy.germanPunctuationCue = (cue, offset)
            }
            copy.parsedParts = parts
            return copy
        }
        // VoiceOver's genuine selection feedback is also an annotated line,
        // followed by a 500 ms pause and the separate selection state. Split
        // only its first text part and retain the other parts byte-for-byte.
        let phrase: String
        let offset: Int
        let remainder: [SpeechPart]
        if let parts = parsedParts {
            guard case .speech(let item, let sourceOffset)? = parts.first,
                  isGermanSelection(item, sourceOffset: sourceOffset) else { return self }
            phrase = item
            offset = sourceOffset
            remainder = Array(parts.dropFirst())
        } else {
            phrase = text
            offset = trimmedStart
            remainder = []
        }
        guard let match = Self.germanLabelBoundary.firstMatch(in: phrase, range: NSRange(phrase.startIndex..., in: phrase)),
              let head = Range(match.range(at: 1), in: phrase),
              let suffix = Range(match.range(at: 2), in: phrase),
              GermanPronunciation.contextLabelPrompt(String(phrase[head])) != nil else { return self }
        var copy = self
        copy.germanContextLabel = String(phrase[head])
        copy.parsedParts = [.speech(String(phrase[head]), sourceOffset: offset + match.range(at: 1).location),
                            .silence(60),
                            .speech(String(phrase[suffix]), sourceOffset: offset + match.range(at: 2).location)] + remainder
        return copy
    }

    public func readingRuns(_ phrase: String, sourceOffset: Int, primary: String, fallback: String) -> [ReadingFallback.Run] {
        let range = NSRange(location: sourceOffset, length: phrase.utf16.count)
        return ReadingFallback.runs(phrase, primary: primary, fallback: fallback,
                                   spans: languageSpans.compactMap { $0.clipped(to: range) }, rootLocale: rootLocale)
    }

    // Actual German VoiceOver list requests contain the entire numbered item,
    // a 60 ms break, and a separately spoken structural position. A bare N.
    // in ordinary text has no such evidence and could be a date or ordinal.
    private static let firstListPosition = try! NSRegularExpression(pattern: #"\A1\h+von\h+([1-9][0-9]{0,5})\z"#)
    private static let firstListMarker = try! NSRegularExpression(pattern: #"\A1\.\h+([^\r\n]+)\z"#)

    private func germanFirstListMarkerPrompt(_ phrase: String, sourceOffset: Int) -> String? {
        guard !hasExplicitInterpretation, let parts = parsedParts, parts.count == 3,
              case .speech(let item, let offset) = parts[0], item == phrase, offset == sourceOffset,
              case .silence(60) = parts[1], case .speech(let position, _) = parts[2],
              Self.firstListPosition.firstMatch(in: position, range: NSRange(position.startIndex..., in: position)) != nil,
              let match = Self.firstListMarker.firstMatch(in: item, range: NSRange(item.startIndex..., in: item)),
              let label = Range(match.range(at: 1), in: item) else { return nil }
        return "Erstens. " + item[label]
    }

    // Actual German VoiceOver selection feedback: selected content, a 500 ms
    // pause, then the separate role cue "ausgewählt" or "nicht ausgewählt". Permit only existing
    // exact lexical prompts for the entire selected word, never arbitrary
    // fragments, explicit spelling, or surrounding prose.
    private func isGermanSelection(_ phrase: String, sourceOffset: Int) -> Bool {
        guard !hasExplicitInterpretation, let parts = parsedParts, parts.count == 3,
              case .speech(let word, let offset) = parts[0], word == phrase, offset == sourceOffset,
              case .silence(500) = parts[1], case .speech(let role, _) = parts[2],
              ["ausgewählt", "nicht ausgewählt"].contains(role.lowercased()) else { return false }
        return true
    }

    private func germanSelectionPrompt(_ word: String, sourceOffset: Int) -> String? {
        guard isGermanSelection(word, sourceOffset: sourceOffset) else { return nil }
        if let prompt = GermanPronunciation.isolatedPrompt(word) { return prompt }
        // VoiceOver can include neighbouring commas with a selected word.
        // Retain every punctuation/space character and correct only the exact
        // known word or phrase between them, within this proven edit-feedback shape.
        let separators = CharacterSet(charactersIn: ",").union(.whitespacesAndNewlines)
        guard let first = word.rangeOfCharacter(from: separators.inverted),
              let last = word.rangeOfCharacter(from: separators.inverted, options: .backwards),
              let prompt = GermanPronunciation.isolatedPrompt(String(word[first.lowerBound..<last.upperBound])) else { return nil }
        return String(word[..<first.lowerBound]) + prompt + String(word[last.upperBound...])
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
        // An isolated numeral is only eligible if it represents the entire original
        // utterance, not a fragment separated by an SSML break or language run.
        copy.isWholeUtterance = isWholeUtterance && phrase == text && sourceOffset == trimmedStart
        copy.text = phrase
        copy.germanFirstListItemPrompt = germanFirstListMarkerPrompt(phrase, sourceOffset: sourceOffset)
        copy.germanSelectedWordPrompt = germanSelectionPrompt(phrase, sourceOffset: sourceOffset)
        copy.germanSelectionEligible = isGermanSelection(phrase, sourceOffset: sourceOffset)
        let isEchoCue = germanPunctuationCue.map { $0.text == phrase && $0.offset == sourceOffset } ?? false
        copy.germanContextLabelPrompt = (sourceOffset == trimmedStart && phrase == germanContextLabel) || isEchoCue
            ? GermanPronunciation.contextLabelPrompt(phrase) : nil
        if let caret = germanCaretWordPrompts[sourceOffset], parts.contains(.speech(phrase, sourceOffset: sourceOffset)) {
            copy.germanContextLabelPrompt = caret
        }
        copy.germanCaretWordPrompts = [:]
        copy.germanContextLabel = nil
        copy.germanPunctuationCue = nil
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
    private var voiceStack: [(start: Int, anonymous: Bool)] = []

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
        if tag == "voice" { voiceStack.append((request.text.utf16.count, attributes["name"] == "")) }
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
        if tag == "voice", let span = voiceStack.popLast(), span.anonymous {
            request.anonymousVoiceSpans.append(NSRange(location: span.start, length: request.text.utf16.count - span.start))
        }
        if boundaries.contains(tag) { boundary() }
        _ = inlineLocales.popLast()
    }
    private func number(_ value: String) -> Float? {
        Float(value.filter { $0.isNumber || ".+-".contains($0) })
    }
}
