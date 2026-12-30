import XCTest
@testable import SpeechCore

final class GermanWeekdayDateTests: XCTestCase {
    func testCalendarDayWithoutInventingMonth() throws {
        let stems = ["erster", "zweiter", "dritter", "vierter", "fünfter", "sechster", "siebter", "achter", "neunter", "zehnter", "elfter", "zwölfter", "dreizehnter", "vierzehnter", "fünfzehnter", "sechzehnter", "siebzehnter", "achtzehnter", "neunzehnter", "zwanzigster", "einundzwanzigster", "zweiundzwanzigster", "dreiundzwanzigster", "vierundzwanzigster", "fünfundzwanzigster", "sechsundzwanzigster", "siebenundzwanzigster", "achtundzwanzigster", "neunundzwanzigster", "dreißigster", "einunddreißigster"]
        for (short, full) in [("Mo","Montag"),("Di","Dienstag"),("Mi","Mittwoch"),("Do","Donnerstag"),("Fr","Freitag"),("Sa","Samstag"),("So","Sonntag")] {
            for i in 1...31 {
                for sep in ["., ", ". "] {
                    let input = short + sep + "\(i)."
                    XCTAssertEqual(SpeechRequest(text: input).synthesisText(language: "de"), full + ", " + stems[i-1], input)
                    XCTAssertEqual(SpeechRequest(text: input).synthesisText(language: "en"), input)
                    if i < 10 {
                        XCTAssertEqual(SpeechRequest(text: short + sep + "0\(i).").synthesisText(language: "de"), full + ", " + stems[i-1])
                    }
                }
            }
        }
    }
    func testDateLimitsSpellingAndOtherContexts() throws {
        for text in ["Mi., 0.","Mi., 32.","Mi., 30.12.","Mi., 30.12.2026","Mi.","Mi., 30","Mi., 30. Januar","Fr., 30 Euro","Fr. 30.–","Mio., 30.","Am Mi., 30. treffen wir uns.","mi., 30.","Mi., 003.","https://example.com/Mi., 30."] {
            XCTAssertEqual(SpeechRequest(text: text).synthesisText(language: "de"), text)
        }
        let literal = try SpeechRequest.parse("<speak><say-as interpret-as='verbatim'>Mi., 30.</say-as></speak>")
        XCTAssertEqual(literal.synthesisText(language: "de"), "Mi., 30.")
        let nested = try SpeechRequest.parse("<speak>Termin<break time='60ms'/>Mi., 30.<break time='60ms'/>Dezember</speak>")
        if case .speech(let text, let offset) = nested.parts[2] {
            XCTAssertEqual(nested.speechPart(text, sourceOffset: offset).synthesisText(language: "de"), "Mi., 30.")
        } else { XCTFail("Expected text") }
    }
}
