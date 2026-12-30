import XCTest
@testable import SpeechCore

final class GermanRegressionTests: XCTestCase {
    // These are previously exercised file/ratio/date/ordinary prose contexts.
    // The German short-request fixes must not change their Swift prompt; the
    // existing Rust runtime retains responsibility for their normalization.
    func testGermanTargetedFixesLeaveOtherContextsUntouched() throws {
        let examples = [
            "Take 42", "Take-42", "Take_42", "Take42", "Aufnahme-Take-42",
            "Studio-Warme-Stimme-Take-42", "Studio-Warme-Stimme-Take-21",
            "Studio-Warme-Stimme-Take-104", "Studio-Warme-Stimme-Take-042.mp3",
            "Aufnahme-18", "Aufnahme-203", "Aufnahme-999", "Aufnahme-1024", "Take-015",
            "Nummer 73 wurde gespeichert.", "Die richtige Nummer ist 460.",
            "1/2 Liter Milch", "Das Stück steht im 6/8-Takt.", "Die Kompressionsrate beträgt 4:1.",
            "Die Mannschaft gewann mit 3:2.", "Das dauert 1:15 Minuten.",
            "Der Zug fährt um 07:05 Uhr ab.", "27.12.2026", "iOS 27.3.1", "macOS 27.3.1 installiert",
            "192.168.178.1", "1.166 Aufrufe", "1.168 Aufrufe", "2.345 Aufrufe", "12.345 Aufrufe",
            "Das Video hat 1.167 Aufrufe.", "Heute: 1.167 Aufrufe", "1.167 Aufrufe insgesamt",
            "1.167 Aufrufe 1.167 Aufrufe", "Das Audioarchiv enthält 125.000 Dateien.",
            "Das geschieht fast unmerklich.", "Geräuschesuche _ Projekt"
        ]
        for input in examples {
            let request = try SpeechRequest.parse("<speak xml:lang='de-DE'>\(input)</speak>")
            XCTAssertEqual(request.synthesisText(language: "de", voiceLocale: "de-DE"), input, input)
            XCTAssertEqual(SpeechRequest(text: input).synthesisText(language: "de"), input, input)
        }
    }
}
