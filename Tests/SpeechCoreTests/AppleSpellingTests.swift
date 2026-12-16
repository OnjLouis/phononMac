import XCTest
@testable import SpeechCore

final class AppleSpellingTests: XCTestCase {
    func testSpellingIsOnlyAppliedToMarkedText() throws {
        let request = try SpeechRequest.parse("<speak>  G then <say-as interpret-as='characters'>GU7</say-as> then U.  </speak>")
        XCTAssertEqual(request.synthesisText(language: "en"), "G then jee! you! seven! then U.")
        let other = try SpeechRequest.parse("<speak><say-as interpret-as='date'>7</say-as></speak>")
        XCTAssertEqual(other.synthesisText(language: "en"), "7")
        XCTAssertEqual(SpeechRequest(text: "G").synthesisText(language: "en"), "G")
    }

    func testLocalizedDigitsAndLetters() throws {
        let request = try SpeechRequest.parse("<speak><say-as interpret-as='spell-out'>Z\u{0667}</say-as></speak>")
        XCTAssertEqual(request.synthesisText(language: "en", voiceLocale: "en-US"), "zee! seven!")
        XCTAssertEqual(request.synthesisText(language: "en", voiceLocale: "en-GB"), "zed! seven!")
        XCTAssertEqual(request.synthesisText(language: "pl"), "zet! siedem!")
        let arabic = try SpeechRequest.parse("<speak>\u{0628} <say-as interpret-as='characters'>\u{062f}</say-as></speak>")
        XCTAssertEqual(arabic.synthesisText(language: "ar"), "\u{0628} \u{062f}\u{064e}\u{0627}\u{0644}\u{0652}!")
    }

    func testControlDoesNotChangeLiteralShortcuts() {
        let request = SpeechRequest(text: "Hold CTRL (or tap Ctrl). Ctrl+A Ctrl + A ctrl.exe Dr St")
        XCTAssertEqual(request.synthesisText(language: "en"), "Hold Control (or tap Control). Ctrl+A Ctrl + A ctrl.exe Dr St")
        XCTAssertEqual(request.synthesisText(language: "de"), request.text)
    }
}
