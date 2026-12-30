import XCTest
@testable import SpeechCore

final class GermanQuantityCandidateTests: XCTestCase {
    // The Jette VoiceOver listening test confirmed these quantity contexts.
    // Other nouns remain unchanged until their accent problems are resolved.
    func testGerman1167InShortQuantityReadouts() throws {
        let examples = [
            ("1167", "elfhundert siebenundsechzig"),
            ("1.167", "elfhundert siebenundsechzig"),
            ("1.167.", "elfhundert siebenundsechzig."),
            ("1167 Aufrufe", "elfhundert siebenundsechzig Aufrufe"),
            ("1.167 Aufrufe", "elfhundert siebenundsechzig Aufrufe"),
            ("1.167 Aufrufe.", "elfhundert siebenundsechzig Aufrufe."),
            ("1.167 Dateien", "elfhundert siebenundsechzig Dateien"),
            ("Aufrufe: 1.167", "Aufrufe: elfhundert siebenundsechzig")
        ]
        for (input, expected) in examples {
            let request = try SpeechRequest.parse("<speak xml:lang='de-DE'>\(input)</speak>")
            XCTAssertEqual(request.synthesisText(language: "de", voiceLocale: "de-DE"), expected, input)
            XCTAssertEqual(SpeechRequest(text: input).synthesisText(language: "de"), expected, input)
        }
        for unchanged in ["1.166 Aufrufe", "1.168 Aufrufe", "2.345 Aufrufe", "1.167 Aufrufe insgesamt",
                          "Heute: 1.167 Aufrufe", "Das Video hat 1.167 Aufrufe.", "1.167 Aufrufe 1.167 Aufrufe",
                          "1,167", "1.167.1", "version 1.167", "Take-1167", "1.167.wav", "1167 MB",
                          "1.167 Personen", "1.167 Euro", "1167 Personen", "1167 Euro", "1.167 Aufrufe!", "Aufrufe: 1.167 Personen", "elfhundert siebenundsechzig"] {
            XCTAssertEqual(SpeechRequest(text: unchanged).synthesisText(language: "de"), unchanged)
        }
        for language in ["en", "fr", "no", "sv"] {
            XCTAssertEqual(SpeechRequest(text: "1.167 Aufrufe").synthesisText(language: language), "1.167 Aufrufe")
        }
        let explicit = try SpeechRequest.parse("<speak><say-as interpret-as='characters'>1167</say-as></speak>")
        XCTAssertNotEqual(explicit.synthesisText(language: "de"), "elfhundert siebenundsechzig")
    }
}
