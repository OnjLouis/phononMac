import XCTest
@testable import SpeechCore

final class GermanAppNameTests: XCTestCase {
    func testExactAppLabelsAndNotificationsOnly() throws {
        let pairs = [("CHATGPT", "Chat GPT"),("ChatGPT", "Chat GPT"),("FACEBOOK", "Facebook"),("APPLE MUSIC", "Apple Music"),("APPLE MAIL", "Apple Mail"),("MESSENGER", "Messenger"),("OUTLOOK", "Outlook"),("FIREFOX", "Firefox"),("ONEDRIVE", "OneDrive"),("PRO TOOLS", "Pro Tools"),("VOICEOVER", "VoiceOver"),("APP STORE", "App Store"),("TESTFLIGHT", "TestFlight")]
        for (raw, expected) in pairs {
            for tail in ["", " Neue Nachricht", ": Neue Nachricht"] {
                let text = raw + tail
                XCTAssertEqual(SpeechRequest(text: text).synthesisText(language: "de", allowsJetteCandidates: true), expected + tail)
                XCTAssertEqual(SpeechRequest(text: text).synthesisText(language: "de"), text)
                XCTAssertEqual(SpeechRequest(text: text).synthesisText(language: "en", allowsJetteCandidates: true), text)
                let spelled = try SpeechRequest.parse("<speak><say-as interpret-as='characters'>\(text)</say-as></speak>")
                XCTAssertEqual(spelled.synthesisText(language: "de", allowsJetteCandidates: true), spelled.synthesisText(language: "de"))
            }
        }
        for control in ["MIDI", "USB", "PDF", "HTTP", "FACEBOOK_ACCOUNT", "FACEBOOK.COM", "CHATGPT-API", "https://facebook.com", "FACEBOOK 2.0", "Apfel", "XING", "App FACEBOOK geöffnet.", "Instagram", "INSTAGRAM", "FACEBOOK Nachricht von Anna"] {
            XCTAssertEqual(SpeechRequest(text: control).synthesisText(language: "de", allowsJetteCandidates: true), control)
        }
    }
}
