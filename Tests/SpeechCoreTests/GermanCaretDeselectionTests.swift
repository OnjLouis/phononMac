import XCTest
@testable import SpeechCore

final class GermanCaretDeselectionTests: XCTestCase {
    func testRealCopiedCaretAnnouncementPreservesAllWordsAndOffsets() throws {
        for (word, correction, line) in [("ihm", "iehm", 1), ("Bindestrich", "Binde-strich", 3), ("Teststimme", "Tsst–Stímme", 5)] {
            let middle = "nicht ausgewählt Zeile \(line) Einfügemarke am Wortende von:"
            let flat = "\(word) \(middle) \(word)"
            let expected = [correction, middle, correction]
            let markup = "<speak><lang xml:lang='de'><voice name=''>\(flat)</voice></lang></speak>"
            let original = try SpeechRequest.parse(markup)
            let r = original.withGermanLabelBoundary(language: "de", allowsJetteCandidates: true)
            XCTAssertEqual(r.text, flat)
            XCTAssertEqual(r.parts, [.speech(word, sourceOffset: 0), .silence(60), .speech(middle, sourceOffset: word.utf16.count + 1), .silence(60), .speech(word, sourceOffset: flat.utf16.count - word.utf16.count)])
            XCTAssertEqual(prompts(r), expected)
            let split = try SpeechRequest.parse("<speak><lang xml:lang='de'><voice name=''>\(word)</voice><voice name=''><break time='500ms'/>\(middle) \(word)</voice></lang></speak>")
            let segmented = split.withGermanLabelBoundary(language: "de", allowsJetteCandidates: true)
            XCTAssertEqual(segmented.text, flat)
            XCTAssertEqual(segmented.parts[1], .silence(500))
            XCTAssertEqual(prompts(segmented), expected)
            XCTAssertEqual(original.withGermanLabelBoundary(language: "de", allowsJetteCandidates: false).parts, original.parts)
            XCTAssertEqual(original.withGermanLabelBoundary(language: "en", allowsJetteCandidates: true).parts, original.parts)
        }
    }
    func testActualDeselectedListsRetainCommasAndSpaces() throws {
        for (separator, line) in [(", ", 7), (" ", 9)] {
            let head = ["ihm", "Bindestrich", "Teststimme"].joined(separator: separator)
            let corrected = ["iehm", "Binde-strich", "Tsst–Stímme"].joined(separator: separator)
            let middle = "nicht ausgewählt Zeile \(line) Einfügemarke am Wortende von:"
            let full = "\(head) \(middle) Teststimme"
            let cases = ["<speak><lang xml:lang='de'><voice name=''>\(full)</voice></lang></speak>", "<speak><lang xml:lang='de'><voice name=''>\(head)</voice><voice name=''><break time='500ms'/>\(middle) Teststimme</voice></lang></speak>"]
            for markup in cases {
                let original = try SpeechRequest.parse(markup)
                let r = original.withGermanLabelBoundary(language: "de", allowsJetteCandidates: true)
                XCTAssertEqual(r.text, full)
                XCTAssertEqual(prompts(r), [corrected, middle, "Tsst–Stímme"])
                XCTAssertEqual(r.parts.first, .speech(head, sourceOffset: 0))
                XCTAssertEqual(r.parts.last, .speech("Teststimme", sourceOffset: full.utf16.count - "Teststimme".utf16.count))
            }
        }
        let unrelated = "ihm unbekannt Teststimme nicht ausgewählt Zeile 4 Einfügemarke am Wortende von: Unbekannt"
        let request = try SpeechRequest.parse("<speak><voice name=''>\(unrelated)</voice></speak>")
        XCTAssertEqual(request.withGermanLabelBoundary(language: "de", allowsJetteCandidates: true).parts, request.parts)
    }

    func testAllPunctuationIsPreservedInKnownCaretLists() throws {
        for symbol in [",", ".", ":", ";", "!", "?", "-", "–", "—", "/", "\\", "_", "@", "+", "=", "#", "*", "()", "{}", "[]", "„“", "…", "€", "%", "&"] {
            for separator in [symbol, " \(symbol) "] {
                let phrase = ["ihm", "Bindestrich", "Teststimme"].joined(separator: separator)
                let expected = ["iehm", "Binde-strich", "Tsst–Stímme"].joined(separator: separator)
                XCTAssertEqual(GermanPronunciation.caretLexicalPrompt(phrase), expected, phrase)
            }
        }
        XCTAssertEqual(GermanPronunciation.caretLexicalPrompt("(ihm): [Bindestrich] – Teststimme!"), "(iehm): [Binde-strich] – Tsst–Stímme!")
        XCTAssertEqual(GermanPronunciation.caretLexicalPrompt("VoiceOver-Ansage: Teststimme"), "VoiceOver An-sa-ge: Tsst–Stímme")
        XCTAssertNil(GermanPronunciation.caretLexicalPrompt("ihm: unbekannt – Teststimme"))
        XCTAssertNil(GermanPronunciation.caretLexicalPrompt("https://example.com/ihm"))
    }

    func testCaretRequiresBoundedRecognitionAndProtectsUnrelatedMarkup() throws {
        for input in ["ihm nicht ausgewählt", "ihm ausgewählt Zeile 1 Einfügemarke am Wortende von: ihm", "Unbekannt nicht ausgewählt Zeile 1 Einfügemarke am Wortende von: Test", "ihm nicht ausgewählt Zeile 0 Einfügemarke am Wortende von: ihm", "Die Ansage ist ihm nicht ausgewählt Zeile 1 Einfügemarke am Wortende von: der ganze Text"] {
            let r = try SpeechRequest.parse("<speak><voice name=''>\(input)</voice></speak>")
            XCTAssertEqual(r.withGermanLabelBoundary(language: "de", allowsJetteCandidates: true).parts, r.parts)
        }
        let input = "ihm nicht ausgewählt Zeile 1 Einfügemarke am Wortende von: ihm"
        let unmarked = SpeechRequest(text: input)
        XCTAssertEqual(unmarked.withGermanLabelBoundary(language: "de", allowsJetteCandidates: true).parts, unmarked.parts)
        let literal = try SpeechRequest.parse("<speak><voice name=''><say-as interpret-as='verbatim'>\(input)</say-as></voice></speak>")
        XCTAssertEqual(literal.withGermanLabelBoundary(language: "de", allowsJetteCandidates: true).parts, literal.parts)
    }
    private func prompts(_ r: SpeechRequest) -> [String] {
        r.parts.compactMap { part in
            guard case .speech(let text, let offset) = part else { return nil }
            return r.speechPart(text, sourceOffset: offset).synthesisText(language: "de", allowsJetteCandidates: true)
        }
    }
}
