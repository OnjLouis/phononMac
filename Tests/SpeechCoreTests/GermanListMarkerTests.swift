import XCTest
@testable import SpeechCore

final class GermanListMarkerTests: XCTestCase {
    private func split(_ marker: String, _ label: String, _ position: String, delay: Int = 60) throws -> SpeechRequest {
        try SpeechRequest.parse("<speak><prosody rate='189.99998%' volume='-1.4116213dB'><lang xml:lang='de'><voice name=''>\(marker). \(label)</voice><voice name=''><break time='\(delay)ms'/>\(position)</voice></lang></prosody></speak>")
    }
    private func prompts(_ request: SpeechRequest, language: String = "de") -> [String] {
        request.parts.compactMap { part in
            guard case .speech(let text, let offset) = part else { return nil }
            return request.speechPart(text, sourceOffset: offset).synthesisText(language: language, voiceLocale: language + "-DE")
        }
    }
    func testVerifiedGermanFirstListMarker() throws {
        XCTAssertEqual(prompts(try split("1", "Erster nummerierter Eintrag", "1 von 2")), ["Erstens. Erster nummerierter Eintrag", "eins von zwei"])
        XCTAssertEqual(prompts(try split("1", " Erster nummerierter Eintrag", "1 von 2")), ["Erstens. Erster nummerierter Eintrag", "eins von zwei"])
        XCTAssertEqual(prompts(try split("1", "Aufnahme 42 speichern", "1 von 3")), ["Erstens. Aufnahme 42 speichern", "eins von drei"])
        for (marker, position) in [("2", "2 von 2"), ("7", "1 von 2"), ("8", "2 von 2")] {
            let request = try split(marker, "Test Delta", position)
            XCTAssertEqual(prompts(request).first, "\(marker). Test Delta")
        }
        XCTAssertEqual(prompts(try split("1", "Erster nummerierter Eintrag", "1 von 2"), language: "en").first, "1. Erster nummerierter Eintrag")
        XCTAssertEqual(prompts(try split("1", "Januar", "Test Delta")).first, "Erster Januar")
        XCTAssertEqual(prompts(try split("1", "Januar", "1 von 2")).first, "Erster Januar")
        XCTAssertEqual(prompts(try split("1", "Erster nummerierter Eintrag", "3 von 2")).first, "1. Erster nummerierter Eintrag")
        XCTAssertEqual(prompts(try split("1", "Erster nummerierter Eintrag", "1 von 2", delay: 150)).first, "1. Erster nummerierter Eintrag")
        XCTAssertEqual(prompts(try SpeechRequest.parse("<speak><voice name=''>1. Erster nummerierter Eintrag</voice></speak>")).first, "Erstens. Erster nummerierter Eintrag")
        XCTAssertNotEqual(prompts(try SpeechRequest.parse("<speak><voice name=''><say-as interpret-as='characters'>1.</say-as> Erster nummerierter Eintrag</voice><voice name=''><break time='60ms'/>1 von 2</voice></speak>")).first, "Erstens. Erster nummerierter Eintrag")
    }
    func testRedundantFirstOrdinalInPlainTextKeepsLabel() throws {
        for (input, expected) in [("1. Erster nummerierter Eintrag", "Erstens. Erster nummerierter Eintrag"), ("1. Erste Schritte", "Erstens. Erste Schritte"), ("1. Erstes Beispiel", "Erstens. Erstes Beispiel"), ("1.  Erster Versuch", "Erstens. Erster Versuch")] {
            XCTAssertEqual(SpeechRequest(text: input).synthesisText(language: "de"), expected)
            XCTAssertEqual(SpeechRequest(text: input).synthesisText(language: "en"), input)
            let explicit = try SpeechRequest.parse("<speak><say-as interpret-as='verbatim'>\(input)</say-as></speak>")
            XCTAssertEqual(explicit.synthesisText(language: "de"), input)
        }
        for unchanged in ["1. Öffne das Dokument.", "2. Zweiter Eintrag", "7. Erster nummerierter Eintrag", "Am 1. Januar beginnt das Jahr.", "Der 1. Take ist fertig.", "1. Versuch", "1. Weltkrieg", "Abschnitt 1. Erster Eintrag", "1. Erster\nEintrag"] {
            XCTAssertEqual(SpeechRequest(text: unchanged).synthesisText(language: "de"), unchanged)
        }
        let whole = SpeechRequest(text: "Abschnitt 1. Erster Eintrag")
        XCTAssertEqual(whole.speechPart("1. Erster Eintrag", sourceOffset: 10).synthesisText(language: "de"), "1. Erster Eintrag")
    }

}
