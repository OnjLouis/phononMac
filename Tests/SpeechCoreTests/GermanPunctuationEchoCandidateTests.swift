import XCTest
@testable import SpeechCore

final class GermanPunctuationEchoCandidateTests: XCTestCase {
    // Candidate names only: actual VoiceOver spelling and segmentation must
    // be captured before adding them to the production allowlist.
    let cues: Set<String> = ["linke Klammer", "rechte Klammer", "linke eckige Klammer", "rechte eckige Klammer", "linke geschweifte Klammer", "rechte geschweifte Klammer", "Gedankenstrich", "Bindestrich", "Punkt", "Komma", "Doppelpunkt", "Semikolon", "Fragezeichen", "Ausrufezeichen", "Anführungszeichen", "Apostroph", "Unterstrich", "Halbgeviertstrich", "Geviertstrich"]
    func testCandidateStructuresPreserveWordCueAndOffsets() throws {
        for cue in cues {
            for (word, prompt) in [("gesprochen","gesprochen"),("ihm","iehm"),("Quelle","Kwellle"),("Teststimme","Tsst–Stímme")] {
                let r = try SpeechRequest.parse("<speak><lang xml:lang='de'><voice name=''>\(word)</voice><voice name=''>\(cue)</voice></lang></speak>")
                let result = r.withGermanLabelBoundary(language: "de", allowsJetteCandidates: true, echoCues: cues)
                XCTAssertEqual(result.parts, [.speech(word, sourceOffset: 0), .silence(60), .speech(cue, sourceOffset: word.utf16.count+1)], cue)
                XCTAssertEqual(result.text, r.text)
                let headPrompt = result.speechPart(word, sourceOffset: 0).synthesisText(language: "de", allowsJetteCandidates: true)
                XCTAssertEqual(headPrompt, prompt)
                if !["rechte Klammer", "linke eckige Klammer", "rechte eckige Klammer", "linke geschweifte Klammer", "rechte geschweifte Klammer", "Fragezeichen", "Punkt", "Komma", "Doppelpunkt", "Semikolon", "Unterstrich", "Bindestrich", "Halbgeviertstrich", "Geviertstrich"].contains(cue) {
                    XCTAssertEqual(r.withGermanLabelBoundary(language: "de", allowsJetteCandidates: true).parts, r.parts)
                }
            }
        }
    }
    func testCapturedPunctuationEchoes() throws {
        for cue in ["rechte Klammer", "rechte eckige Klammer", "linke geschweifte Klammer", "rechte geschweifte Klammer", "Fragezeichen", "Punkt", "Komma", "Doppelpunkt", "Semikolon", "Unterstrich", "Bindestrich", "Halbgeviertstrich", "Geviertstrich"] {
            let r = try SpeechRequest.parse("<speak><prosody pitch='+0.0%' rate='189.99998%' volume='-1.4116213dB'><lang xml:lang='de'><voice name=''>gesprochen</voice><voice name=''>\(cue)</voice></lang></prosody></speak>")
            let result = r.withGermanLabelBoundary(language: "de", allowsJetteCandidates: true)
            XCTAssertEqual(result.parts, [.speech("gesprochen", sourceOffset: 0), .silence(60), .speech(cue, sourceOffset: 11)])
            XCTAssertEqual(result.text, r.text)
            XCTAssertEqual(result.rate, r.rate)
            XCTAssertEqual(result.volume, r.volume)
            XCTAssertEqual(result.speechPart(cue, sourceOffset: 11).synthesisText(language: "de", allowsJetteCandidates: true), GermanPronunciation.contextLabelPrompt(cue) ?? cue)
        }
    }

    func testCapturedOpeningSquareBracketIsNotSpokenTwice() throws {
        for (word, prompt) in [("gesprochen", "gesprochen"), ("ihm", "iehm"), ("Quelle", "Kwellle"), ("Teststimme", "Tsst–Stímme")] {
            let r = try SpeechRequest.parse("<speak><prosody pitch='+0.0%' rate='189.99998%' volume='-1.4116213dB'><lang xml:lang='de'><voice name=''>\(word)[ </voice><voice name=''>linke eckige Klammer</voice></lang></prosody></speak>")
            let result = r.withGermanLabelBoundary(language: "de", allowsJetteCandidates: true)
            XCTAssertEqual(result.text, word + "[ linke eckige Klammer")
            XCTAssertEqual(result.parts, [.speech(word, sourceOffset: 0), .silence(60), .speech("linke eckige Klammer", sourceOffset: word.utf16.count+2)])
            XCTAssertEqual(result.speechPart(word, sourceOffset: 0).synthesisText(language: "de", allowsJetteCandidates: true), prompt)
        }
        for raw in ["<speak>gesprochen[ linke eckige Klammer</speak>", "<speak><voice name=''>gesprochen[</voice><voice name=''>rechte eckige Klammer</voice></speak>", "<speak><voice name=''>gesprochen[[</voice><voice name=''>linke eckige Klammer</voice></speak>", "<speak><voice name=''>gesprochen(</voice><voice name=''>linke eckige Klammer</voice></speak>", "<speak><voice name=''>Ich habe gesprochen[</voice><voice name=''>linke eckige Klammer</voice></speak>", "<speak><voice name=''>gesprochen – </voice></speak>", "<speak><voice name=''>[ gesprochen</voice></speak>"] {
            let r = try SpeechRequest.parse(raw)
            XCTAssertEqual(r.withGermanLabelBoundary(language: "de", allowsJetteCandidates: true).parts, r.parts, raw)
        }
    }
    func testCandidateNormalTextAndAmbiguousPhrasesNotSplit() throws {
        for cue in cues {
            for raw in ["<speak>gesprochen \(cue)</speak>", "<speak><voice name=''>gesprochen \(cue)</voice></speak>", "<speak><voice name=''>Ich habe gesprochen</voice><voice name=''>\(cue)</voice></speak>", "<speak><voice name=''>27</voice><voice name=''>\(cue)</voice></speak>", "<speak><voice name=''>gesprochen</voice><break time='400ms'/><voice name=''>\(cue)</voice></speak>", "<speak><lang xml:lang='en'><voice name=''>gesprochen</voice><voice name=''>\(cue)</voice></lang></speak>", "<speak><voice name=''>gesprochen<voice name=''>\(cue)</voice></voice></speak>", "<speak>vor <voice name=''>gesprochen</voice><voice name=''>\(cue)</voice></speak>", "<speak><voice name=''>gesprochen</voice><voice name=''>\(cue)</voice> danach</speak>"] {
                let r = try SpeechRequest.parse(raw)
                XCTAssertEqual(r.withGermanLabelBoundary(language: "de", allowsJetteCandidates: true, echoCues: cues).parts, r.parts, raw)
            }
        }
        for text in ["Ich habe gesprochen.", "Der Balken liegt quer – nicht längs.", "Studio-Take-42.wav", "27.3.1", "4:1", "3,5 Euro", "Text (in Klammern)", "[] {} ()", "1. Januar", "wichtiger Punkt", "ein Komma", "ein Unterstrich", "ein Bindestrich", "Der Text enthält einen Geviertstrich.", "Gesprochen: Punkt"] {
            let r = SpeechRequest(text: text)
            XCTAssertEqual(r.withGermanLabelBoundary(language: "de", allowsJetteCandidates: true, echoCues: cues).parts, r.parts, text)
        }
    }
}
