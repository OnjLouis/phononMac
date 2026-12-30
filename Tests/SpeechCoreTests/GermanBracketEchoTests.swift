import XCTest
@testable import SpeechCore

final class GermanBracketEchoTests: XCTestCase {
    func testRealInputEchoShapeKeepsWordAndPunctuationSeparate() throws {
        for (word, prompt) in [("gesprochen","gesprochen"),("Gesprochen","Gesprochen"),("ihm","iehm"),("Bindestrich","Binde-strich"),("Teststimme","Tsst–Stímme"),("Quelle","Kwellle"),("Apfel","Apfel"),("Ausschnitte","Ausß Schnítte"),("Claude","Klohd")] {
            let raw = "<speak><prosody pitch='+0.0%' rate='189.99998%' volume='-1.4116213dB'><lang xml:lang='de'><voice name=''>\(word)</voice><voice name=''>rechte Klammer</voice></lang></prosody></speak>"
            let original = try SpeechRequest.parse(raw)
            let result = original.withGermanLabelBoundary(language: "de", allowsJetteCandidates: true)
            XCTAssertEqual(result.text, word + " rechte Klammer")
            XCTAssertEqual(result.parts, [.speech(word, sourceOffset: 0), .silence(60), .speech("rechte Klammer", sourceOffset: word.utf16.count+1)])
            XCTAssertEqual(result.rate, original.rate)
            XCTAssertEqual(result.pitch, original.pitch)
            XCTAssertEqual(result.volume, original.volume)
            let prompts = result.parts.compactMap { part -> String? in
                guard case .speech(let text, let offset) = part else { return nil }
                return result.speechPart(text, sourceOffset: offset).synthesisText(language: "de", allowsJetteCandidates: true)
            }
            XCTAssertEqual(prompts, [prompt, "rechte Klammer"], word)
            XCTAssertEqual(original.withGermanLabelBoundary(language: "de", allowsJetteCandidates: false).parts, original.parts)
        }
    }
    func testNormalTextOtherTagsAndCuesUnaffected() throws {
        for raw in ["<speak>gesprochen rechte Klammer</speak>", "<speak><voice name=''>gesprochen rechte Klammer</voice></speak>", "<speak><voice name='Jette'>gesprochen</voice><voice name='Jette'>rechte Klammer</voice></speak>", "<speak><lang xml:lang='en'><voice name=''>gesprochen</voice><voice name=''>rechte Klammer</voice></lang></speak>", "<speak><voice name=''><say-as interpret-as='characters'>gesprochen</say-as></voice><voice name=''>rechte Klammer</voice></speak>", "<speak><voice name=''>gesprochen</voice><break time='400ms'/><voice name=''>rechte Klammer</voice></speak>", "<speak><voice name=''>gesprochen</voice><voice name=''>linke Klammer</voice></speak>", "<speak><voice name=''>Ich habe gesprochen</voice><voice name=''>rechte Klammer</voice></speak>", "<speak><voice name=''>42</voice><voice name=''>rechte Klammer</voice></speak>", "<speak><voice name=''>gesprochen</voice><voice name=''>rechte Klammer</voice><voice name=''>weiter</voice></speak>", "<speak>Ich habe gesprochen.</speak>"] {
            let original = try SpeechRequest.parse(raw)
            XCTAssertEqual(original.withGermanLabelBoundary(language: "de", allowsJetteCandidates: true).parts, original.parts, raw)
        }
    }
}
