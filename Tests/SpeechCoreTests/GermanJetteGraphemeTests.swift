import XCTest
@testable import SpeechCore

final class GermanJetteGraphemeTests: XCTestCase {
    private let pairs = [("ch", "zeh! hah!"), ("Ch", "zeh! hah!"), ("CH", "zeh! hah!"),
                         ("sch", "ess! zeh! hah!"), ("Sch", "ess! zeh! hah!"), ("SCH", "ess! zeh! hah!"),
                         ("qu", "Kuh-U"), ("Qu", "Kuh-U"), ("QU", "Kuh-U"),
                         ("quer", "kwer"), ("Quer", "Kwer"), ("Quelle", "Kwellle"), ("quelle", "Kwellle"),
                         ("Querverweis", "Kwehr-Verweis"), ("Querschnitt", "Kwer-Schnitt"),
                         ("Querflöte", "Kwehr-Flöte"), ("Quittung", "Kwitthung"),
                         ("JAWS", "Djaws"), ("Jaws", "Djaws"), ("Quiche", "Kiesch"), ("Des", "Dess"), ("Des-Dur", "Dess-Dur")]
    func testCandidatesAreOptInForResolvedJetteOnly() throws {
        for (input, expected) in pairs {
            let request = SpeechRequest(text: input)
            XCTAssertEqual(request.synthesisText(language: "de", allowsJetteCandidates: true), expected, input)
            XCTAssertEqual(request.synthesisText(language: "de"), input, input)
            for language in ["en", "fr", "no", "sv"] {
                XCTAssertEqual(request.synthesisText(language: language, allowsJetteCandidates: true), input, input)
            }
            for (prefix, suffix) in [("", ","), ("(", ")"), ("„", "“"), ("", "!"), ("#", ""), ("/", "/")] {
                XCTAssertEqual(SpeechRequest(text: prefix + input + suffix).synthesisText(language: "de", allowsJetteCandidates: true), prefix + expected + suffix, input)
            }
            for mode in ["verbatim", "cardinal", "characters"] {
                let request = try SpeechRequest.parse("<speak><say-as interpret-as='\(mode)'>\(input)</say-as></speak>")
                // Explicit requests must keep exactly the ordinary spelling path.
                XCTAssertEqual(request.synthesisText(language: "de", allowsJetteCandidates: true), request.synthesisText(language: "de"), input)
            }
        }
    }
    func testCandidatesRespectSelectionAndKeepCue() throws {
        for (word, expected) in pairs {
            for role in ["ausgewählt", "nicht ausgewählt"] {
                let request = try SpeechRequest.parse("<speak xml:lang='de-DE'>\(word),<break time='500ms'/>\(role)</speak>")
                let variants = request.parts.compactMap { part -> String? in
                    guard case .speech(let text, let offset) = part else { return nil }
                    return request.speechPart(text, sourceOffset: offset).synthesisText(language: "de", allowsJetteCandidates: true)
                }
                XCTAssertEqual(variants, [expected + ",", role], word)
                let ordinary = request.parts.compactMap { part -> String? in
                    guard case .speech(let text, let offset) = part else { return nil }
                    return request.speechPart(text, sourceOffset: offset).synthesisText(language: "de")
                }
                XCTAssertEqual(ordinary, [word + ",", role], word)
            }
        }
    }
    func testOtherWordsAndMixedContextsRemainIntact() throws {
        for text in ["Der Weg führt quer über die Straße.", "Die Quelle liegt am Bach.", "Qualität", "Qualifikation", "Quadrat", "Quadratwurzel", "Quarantäne", "Quatsch", "bequem", "Aquarium", "Quartett", "Queue", "Boutique", "ich", "Bach", "Küche", "China", "Chor", "Chance", "Schule", "Schrift", "CH-8000", "Sch. Müller", "querlesen", "Querflöten", "Quittungen", "www.quer.de", "Die Farbe des Buches.", "ch und sch"] {
            XCTAssertEqual(SpeechRequest(text: text).synthesisText(language: "de", allowsJetteCandidates: true), text, text)
        }
        for (text, expected) in [("ch sch qu", "zeh! hah! ess! zeh! hah! Kuh-U"), ("quer; Quelle; Querschnitt", "kwer; Kwellle; Kwer-Schnitt"), ("ihm, Bindestrich, quer", "iehm, Binde-strich, kwer")] {
            XCTAssertEqual(SpeechRequest(text: text).synthesisText(language: "de", allowsJetteCandidates: true), expected, text)
        }
        let unrelated = try SpeechRequest.parse("<speak>quer<break time='400ms'/>ausgewählt</speak>")
        if case .speech(let text, let offset) = unrelated.parts[0] {
            XCTAssertEqual(unrelated.speechPart(text, sourceOffset: offset).synthesisText(language: "de", allowsJetteCandidates: true), "quer")
        } else { XCTFail("Expected text") }
        let split = try SpeechRequest.parse("<speak>Der Weg führt <break time='60ms'/>quer<break time='60ms'/> über die Straße.</speak>")
        let spoken = split.parts.compactMap { part -> String? in
            guard case .speech(let text, let offset) = part, text.trimmingCharacters(in: .whitespaces) == "quer" else { return nil }
            return split.speechPart(text, sourceOffset: offset).synthesisText(language: "de", allowsJetteCandidates: true)
        }
        XCTAssertEqual(spoken, ["quer"])
    }
}
