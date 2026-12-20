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
    fileprivate var spellOut: [NSRange] = []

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

    func synthesisText(language: String, voiceLocale: String? = nil) -> String {
        AppleSpelling.text(text, spellOut: spellOut, language: language, voiceLocale: voiceLocale)
    }
}

public enum RequestError: Error { case invalidMarkup, modelUnavailable }

private final class RequestParser: NSObject, XMLParserDelegate {
    var request = SpeechRequest()
    private let boundaries = Set(["voice", "lang", "p", "s", "paragraph", "sentence", "break"])
    private var sayAs: [Int?] = []

    func finish() -> SpeechRequest {
        let text = request.text
        let first = (text as NSString).rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.inverted)
        let leading = first.location == NSNotFound ? text.utf16.count : first.location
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
        if !request.text.isEmpty, request.text.last?.isWhitespace == false { request.text += " " }
    }

    func parser(_ parser: XMLParser, didStartElement element: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String]) {
        let tag = element.lowercased()
        if tag == "say-as" {
            let mode = attributes["interpret-as"]?.lowercased()
            let spell = (mode == "characters" || mode == "spell-out") && !sayAs.contains(where: { $0 != nil })
            sayAs.append(spell ? request.text.utf16.count : nil)
        }
        if boundaries.contains(tag) { boundary() }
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
    func parser(_ parser: XMLParser, foundCharacters string: String) { request.text += string }
    func parser(_ parser: XMLParser, didEndElement element: String, namespaceURI: String?, qualifiedName: String?) {
        let tag = element.lowercased()
        if tag == "say-as", !sayAs.isEmpty, let start = sayAs.removeLast() {
            request.spellOut.append(NSRange(location: start, length: request.text.utf16.count - start))
        }
        if boundaries.contains(tag) { boundary() }
    }
    private func number(_ value: String) -> Float? {
        Float(value.filter { $0.isNumber || ".+-".contains($0) })
    }
}
