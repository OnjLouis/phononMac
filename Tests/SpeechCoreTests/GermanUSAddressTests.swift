import XCTest
@testable import SpeechCore

final class GermanUSAddressTests: XCTestCase {
    func testAddressFieldsPreserveExactDigitsAndNames() throws {
        let original = "548 Market St, PMB 90375, San Francisco, CA 94104"
        let spoken = "fünf vier acht Market Street, P M B neun null drei sieben fünf, San Francisco, C A neun vier eins null vier"
        let pairs = [(original, spoken),
                     ("Die Adresse lautet " + original + ".", "Die Adresse lautet " + spoken + "."),
                     ("548 Market St", "fünf vier acht Market Street"),
                     ("PMB 90375", "P M B neun null drei sieben fünf"),
                     ("San Francisco, CA 94104", "San Francisco, C A neun vier eins null vier"),
                     ("001 Example St., PMB 00007, Boston, MA 02108", "null, null, eins Example Street, P M B null, null, null, null, sieben, Boston, M A null zwei eins null acht"),
                     ("12 Example Street, New York, NY 10001", "eins zwei Example Street, New York, N Y eins, null, null, null, eins")]
        for (raw, expected) in pairs {
            XCTAssertEqual(SpeechRequest(text: raw).synthesisText(language: "de", allowsJetteCandidates: true), expected, raw)
            XCTAssertEqual(SpeechRequest(text: raw).synthesisText(language: "de"), raw)
            XCTAssertEqual(SpeechRequest(text: raw).synthesisText(language: "en", allowsJetteCandidates: true), raw)
            let literal = try SpeechRequest.parse("<speak><say-as interpret-as='verbatim'>\(raw)</say-as></speak>")
            XCTAssertEqual(literal.synthesisText(language: "de", allowsJetteCandidates: true), raw)
        }
    }

    func testOrdinaryNumbersAndUnrecognizedAddressShapesUnchanged() {
        for raw in ["94104", "90375", "548", "94104 Dateien", "CA 94104", "ca. 94104", "St. Peter", "548 St", "PMB", "PMB 1234567", "548 Market St, San Francisco, XX 94104", "San Francisco, CA 94104-1234", "San Francisco, CA 9410", "548 Market St, PMB 90375, San Francisco, CA 94104 Zusatz", "https://example.com/548 Market St", "Der Betrag ist 548 Market St", "548 Market St, PMB 90375, San Francisco, CA 94104. Weitere Angaben"] {
            XCTAssertEqual(SpeechRequest(text: raw).synthesisText(language: "de", allowsJetteCandidates: true), SpeechRequest(text: raw).synthesisText(language: "de"), raw)
        }
    }

    func testLeadingZeroPostalDigits() {
        let words = ["null", "eins", "zwei", "drei", "vier", "fünf", "sechs", "sieben", "acht", "neun"]
        for n in 0...9999 {
            let zip = String(format: "%05d", n)
            let repeated = Swift.zip(zip, zip.dropFirst()).contains { $0.0 == $0.1 }
            let expected = zip.map { words[$0.wholeNumberValue!] }.joined(separator: repeated ? ", " : " ")
            XCTAssertEqual(SpeechRequest(text: "Boston, MA " + zip).synthesisText(language: "de", allowsJetteCandidates: true), "Boston, M A " + expected)
        }
    }
}
