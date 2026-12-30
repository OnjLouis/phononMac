import XCTest
@testable import SpeechCore

final class GermanContextLabelTests: XCTestCase {
    func testKnownLabelAndSuffixAreSeparatedWithCorrectOffsets() throws {
        let pairs = [("ch", "Zeh, Hah"), ("sch", "Ess, Zeh, Hah"), ("QU", "Kuh-U"), ("quer", "kwer"), ("Quelle", "Kwellle"), ("Querverweis", "Kwehr-Verweis"), ("Querschnitt", "Kwer-Schnitt"), ("Querflöte", "Kwehr-Flöte"), ("Quittung", "Kwitthung"), ("bequem", "bekwem"), ("ihm", "iehm"), ("Bindestrich", "Binde-strich"), ("Teststimme", "Tsst–Stímme"), ("JAWS", "Djaws"), ("Quiche", "Kiesch"), ("Des-Dur", "Dess-Dur")]
        for (word, expected) in pairs {
            for delimiter in [" – ", " — ", "  –  "] {
                let suffix = "Richtig wenn isoliert steht."
                let text = word + delimiter + suffix
                let r = try SpeechRequest.parse("<speak><lang xml:lang='de-DE'>\(text)</lang></speak>").withGermanLabelBoundary(language: "de", allowsJetteCandidates: true)
                XCTAssertEqual(r.text, text)
                XCTAssertTrue(r.needsPhraseRendering(readingFallback: false))
                XCTAssertEqual(r.parts, [.speech(word, sourceOffset: 0), .silence(60), .speech(suffix, sourceOffset: (word + delimiter).utf16.count)])
                let prompts = r.parts.compactMap { part -> String? in
                    guard case .speech(let text, let offset) = part else { return nil }
                    return r.speechPart(text, sourceOffset: offset).synthesisText(language: "de", allowsJetteCandidates: true)
                }
                XCTAssertEqual(prompts, [expected, suffix], text)
            }
        }
    }
    func testSelectedAndDeselectedAnnotatedLabelsRetainRoleAndPause() throws {
        let pairs = [("ch", "Zeh, Hah"),("sch", "Ess, Zeh, Hah"),("qu", "Kuh-U"),("quer", "kwer"),("Quelle", "Kwellle"),("Querverweis", "Kwehr-Verweis"),("Querschnitt", "Kwer-Schnitt"),("Querflöte", "Kwehr-Flöte"),("Quittung", "Kwitthung"),("bequem", "bekwem"),("ihm", "iehm"),("Bindestrich", "Binde-strich"),("Teststimme", "Tsst–Stímme")]
        for (word, prompt) in pairs {
            for role in ["ausgewählt", "nicht ausgewählt", "Nicht ausgewählt"] {
                let label = word + " – Richtig wenn isoliert steht."
                let original = try SpeechRequest.parse("<speak><lang xml:lang='de'><voice name=''>\(label)</voice><voice name=''><break time='500ms'/>\(role)</voice></lang></speak>")
                let r = original.withGermanLabelBoundary(language: "de", allowsJetteCandidates: true)
                XCTAssertEqual(r.text, original.text)
                XCTAssertEqual(r.parts.count, 5)
                XCTAssertEqual(Array(r.parts.suffix(2)), Array(original.parts.suffix(2)))
                XCTAssertEqual(r.parts[1], .silence(60))
                let prompts = r.parts.compactMap { part -> String? in
                    guard case .speech(let text, let offset) = part else { return nil }
                    return r.speechPart(text, sourceOffset: offset).synthesisText(language: "de", allowsJetteCandidates: true)
                }
                XCTAssertEqual(prompts, [prompt, "Richtig wenn isoliert steht.", role])
                XCTAssertEqual(original.withGermanLabelBoundary(language: "de", allowsJetteCandidates: false).parts, original.parts)
            }
        }
        for (pause, role) in [(400,"ausgewählt"),(500,"eingefügt"),(60,"1 von 2")] {
            let original = try SpeechRequest.parse("<speak>quer – Richtig<break time='\(pause)ms'/>\(role)</speak>")
            XCTAssertEqual(original.withGermanLabelBoundary(language: "de", allowsJetteCandidates: true).parts, original.parts)
        }
    }
    func testNormalSentencesAndOtherRequestsRemainUnsegmented() throws {
        for text in ["Der Balken liegt quer – nicht längs.", "Die Farbe des Buches.", "Queue – Billardstock", "Ein Queue liegt auf dem Billardtisch.", "Unbekannt – Richtig", "MIDI 2.0 – Beschreibung", "https://example.com/quer – Richtig", "5–7", "Querflöte-1 – Richtig", "quer-richtig"] {
            let r = SpeechRequest(text: text).withGermanLabelBoundary(language: "de", allowsJetteCandidates: true)
            XCTAssertEqual(r.parts, [.speech(text, sourceOffset: 0)])
            XCTAssertEqual(r.synthesisText(language: "de", allowsJetteCandidates: true), text)
        }
        let text = "quer – Richtig"
        for r in [SpeechRequest(text: text).withGermanLabelBoundary(language: "en", allowsJetteCandidates: true), SpeechRequest(text: text).withGermanLabelBoundary(language: "de", allowsJetteCandidates: false), try SpeechRequest.parse("<speak><say-as interpret-as='verbatim'>\(text)</say-as></speak>").withGermanLabelBoundary(language: "de", allowsJetteCandidates: true), try SpeechRequest.parse("<speak><lang xml:lang='en-US'>\(text)</lang></speak>").withGermanLabelBoundary(language: "de", allowsJetteCandidates: true)] {
            XCTAssertEqual(r.parts, [.speech(text, sourceOffset: 0)])
        }
        let explicit = try SpeechRequest.parse("<speak>quer<break time='500ms'/>ausgewählt</speak>")
        XCTAssertEqual(explicit.withGermanLabelBoundary(language: "de", allowsJetteCandidates: true).parts, explicit.parts)
    }
    func testVerifiedJetteWholeSentencesAndAmbiguities() throws {
        for (text, expected) in [("Ich verwende JAWS.", "Ich verwende Djaws."), ("Heute essen wir Quiche.", "Heute essen wir Kiesch."), ("Die Queue enthält drei Aufgaben.", "Die Kjuu enthält drei Aufgaben.")] {
            XCTAssertEqual(SpeechRequest(text: text).synthesisText(language: "de", allowsJetteCandidates: true), expected)
            XCTAssertEqual(SpeechRequest(text: text).synthesisText(language: "de"), text)
            XCTAssertEqual(SpeechRequest(text: text).synthesisText(language: "en", allowsJetteCandidates: true), text)
            XCTAssertEqual(try SpeechRequest.parse("<speak><say-as interpret-as='verbatim'>\(text)</say-as></speak>").synthesisText(language: "de", allowsJetteCandidates: true), text)
        }
    }
}
