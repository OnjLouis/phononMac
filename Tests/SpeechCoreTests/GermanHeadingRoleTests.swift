import XCTest
@testable import SpeechCore

final class GermanHeadingRoleTests: XCTestCase {
    func testGermanVoiceOverHeadingRoleSegments() throws {
        let levels = ["eins", "zwei", "drei", "vier", "fünf", "sechs"]
        for (index, word) in levels.enumerated() {
            let raw = "Überschrift-Ebene \(index + 1)"
            let spoken = "Überschrift Ebene \(word)"
            // VoiceOver's German heading label is a separate SSML voice segment.
            let request = try SpeechRequest.parse("<speak><prosody pitch='+0.0%' rate='190.00002%' volume='-0.44552746dB'><lang xml:lang='de'><voice name=''>Test Delta</voice><voice name=''><break time='60.0ms'/>\(raw)</voice></lang></prosody></speak>")
            XCTAssertEqual(request.parts, [.speech("Test Delta", sourceOffset: 0), .silence(60), .speech(raw, sourceOffset: 11)])
            let phrases = request.parts.compactMap { part -> String? in
                guard case .speech(let text, let offset) = part else { return nil }
                return request.speechPart(text, sourceOffset: offset).synthesisText(language: "de", voiceLocale: "de-DE")
            }
            XCTAssertEqual(phrases, ["Test Delta", spoken], raw)
            XCTAssertEqual(SpeechRequest(text: raw).synthesisText(language: "de"), spoken)
        }
        for unchanged in ["Überschrift-Ebene 0", "Überschrift-Ebene 7", "Überschrift-Ebene 42", "Überschrift-Ebene 04", "Test Delta Überschrift-Ebene 4", "Überschrift-Ebene 4.1", "Überschrift-Ebene 4.wav", "Überschrift Ebene 4", "Überschrift Ebene vier", "Überschrift-Ebene vier", "Überschrift-Ebene 4 ist größer"] {
            XCTAssertEqual(SpeechRequest(text: unchanged).synthesisText(language: "de"), unchanged)
        }
        for language in ["en", "fr", "no", "sv"] {
            XCTAssertEqual(SpeechRequest(text: "Überschrift-Ebene 4").synthesisText(language: language), "Überschrift-Ebene 4")
        }
        let explicit = try SpeechRequest.parse("<speak><say-as interpret-as='characters'>Überschrift-Ebene 4</say-as></speak>")
        XCTAssertNotEqual(explicit.synthesisText(language: "de"), "Überschrift Ebene vier")
    }
}
