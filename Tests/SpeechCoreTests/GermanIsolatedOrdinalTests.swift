import XCTest
@testable import SpeechCore

final class GermanIsolatedOrdinalTests: XCTestCase {
    func testIsolatedGermanOrdinalNumbers() throws {
        let examples = [(1, "erstens"), (2, "zweitens"), (3, "drittens"), (4, "viertens"), (5, "fünftens"), (6, "sechstens"), (7, "siebtens"), (8, "achtens"), (9, "neuntens"), (10, "zehntens"), (11, "elftens"), (12, "zwölftens"), (16, "sechzehntens"), (17, "siebzehntens"), (19, "neunzehntens"), (20, "zwanzigstens"), (21, "einundzwanzigstens"), (42, "zweiundvierzigstens"), (99, "neunundneunzigstens")]
        for (number, expected) in examples {
            let raw = "\(number)."
            XCTAssertEqual(SpeechRequest(text: raw).synthesisText(language: "de"), expected, raw)
            XCTAssertEqual(try SpeechRequest.parse("<speak xml:lang='de-DE'>\(raw)</speak>").synthesisText(language: "de", voiceLocale: "de-DE"), expected, raw)
        }
        for n in 1...99 {
            let raw = "\(n)."
            let spoken = SpeechRequest(text: raw).synthesisText(language: "de")
            XCTAssertTrue(spoken.hasSuffix("tens"), "\(raw): \(spoken)")
        }
        for unchanged in ["Am 1. Januar beginnt das Jahr.", "Der 1. Take ist fertig.", "1.167 Aufrufe insgesamt", "0.", "01.", "100.", "2026.", "1.2", "1. wav", "1.2.3", "Version 1.", "1.\n2."] {
            XCTAssertEqual(SpeechRequest(text: unchanged).synthesisText(language: "de"), unchanged)
        }
        for language in ["en", "fr", "no", "sv"] {
            XCTAssertEqual(SpeechRequest(text: "1.").synthesisText(language: language), "1.")
        }
        let explicit = try SpeechRequest.parse("<speak><say-as interpret-as='verbatim'>1.</say-as></speak>")
        XCTAssertEqual(explicit.synthesisText(language: "de"), "1.")
    }

    func testOrdinalDoesNotEscapeFullRequestContext() throws {
        let full = "Von den Takes fehlt nur einer: 1."
        XCTAssertEqual(SpeechRequest(text: full).synthesisText(language: "de"), full)
        for markup in [
            "<speak>Am <break time='60ms'/>1.<break time='60ms'/> Januar beginnt das Jahr.</speak>",
            "<speak>Von den Takes fehlt nur einer:<break time='60ms'/>1.</speak>"
        ] {
            let request = try SpeechRequest.parse(markup)
            let fragments = request.parts.compactMap { part -> String? in
                guard case .speech(let text, let offset) = part, text == "1." else { return nil }
                return request.speechPart(text, sourceOffset: offset).synthesisText(language: "de")
            }
            XCTAssertEqual(fragments, ["1."], markup)
        }
        let unparsed = SpeechRequest(text: "Am 1. Januar beginnt das Jahr.")
        XCTAssertEqual(unparsed.speechPart("1.", sourceOffset: 3).synthesisText(language: "de"), "1.")
        let isolated = try SpeechRequest.parse("<speak><break time='60ms'/>1.<break time='60ms'/></speak>")
        let parts = isolated.parts.compactMap { part -> String? in
            guard case .speech(let text, let offset) = part else { return nil }
            return isolated.speechPart(text, sourceOffset: offset).synthesisText(language: "de")
        }
        XCTAssertEqual(parts, ["erstens"])
    }

    func testExplicitInterpretationOfGermanOrdinals() throws {
        for mode in ["cardinal", "verbatim", "characters", "spell-out"] {
            let request = try SpeechRequest.parse("<speak><say-as interpret-as='\(mode)'>1.</say-as></speak>")
            let output = request.synthesisText(language: "de")
            XCTAssertFalse(output.contains("erstens"), mode)
            if mode == "cardinal" || mode == "verbatim" { XCTAssertEqual(output, "1.") }
        }
    }

}
