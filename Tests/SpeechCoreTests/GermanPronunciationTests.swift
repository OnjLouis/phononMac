import XCTest
@testable import SpeechCore

final class GermanPronunciationTests: XCTestCase {
    func testConfirmedIdentifiersRetainEveryValueAndProtectContext() throws {
        let pairs = [("BITV 2.0", "Bit Fau zwei Punkt null"),
                     ("DAISY 2.02", "Daisy zwei Punkt null zwei"),
                     ("C24 Bank", "C vierundzwanzig Bank"),
                     ("Check24", "Check vierundzwanzig"),
                     ("ICD-10-GM", "I C D zehn G M")]
        for (input, expected) in pairs {
            XCTAssertEqual(SpeechRequest(text: input).synthesisText(language: "de"), expected, input)
            XCTAssertEqual(SpeechRequest(text: "Der Begriff lautet \(input).").synthesisText(language: "de"), "Der Begriff lautet \(expected).")
            for (prefix, suffix) in [("„", "“"), ("(", ")"), (", ", ","), ("", ".")] {
                XCTAssertEqual(SpeechRequest(text: prefix + input + suffix).synthesisText(language: "de"), prefix + expected + suffix)
            }
            for lang in ["en", "fr", "no", "sv"] {
                XCTAssertEqual(SpeechRequest(text: input).synthesisText(language: lang), input)
            }
            let literal = try SpeechRequest.parse("<speak><say-as interpret-as='verbatim'>\(input)</say-as></speak>")
            XCTAssertEqual(literal.synthesisText(language: "de"), input)
            for role in ["ausgewählt", "nicht ausgewählt"] {
                let request = try SpeechRequest.parse("<speak>\(input)<break time='500ms'/>\(role)</speak>")
                let phrases = request.parts.compactMap { part -> String? in
                    guard case .speech(let text, let offset) = part else { return nil }
                    return request.speechPart(text, sourceOffset: offset).synthesisText(language: "de")
                }
                XCTAssertEqual(phrases, [expected, role])
            }
        }
        for unchanged in ["BITV 2.1", "BITV 2.01", "DAISY 2.2", "DAISY 2.021", "C42 Bank", "Check25", "Check240", "ICD-11-GM", "ICD-10-GM-2", "§§§ 280 ff. BGB",  "https://example.com/Check24", "#Check24", "C24 Bank App", "Check24.de", "Ich nutze Check24 heute.", "Abs. 2 Satz 1", "SpO2", "HbA1c", "Gruppierte Liste"] {
            XCTAssertEqual(SpeechRequest(text: unchanged).synthesisText(language: "de"), unchanged)
        }
    }

    func testExperimentalLegalGrammarIsNotEnabledInReviewCandidate() {
        for input in ["§ 1167 BGB", "§ 280 Abs. 1 Satz 2 BGB", "§ 170 Abs. 2 StPO", "Az. 5 C 91/27", "§§ 281 ff. BGB", "Art. 103 Abs. 1 GG"] {
            XCTAssertEqual(SpeechRequest(text: input).synthesisText(language: "de", allowsJetteCandidates: true), input)
        }
    }

    func testUserSuggestedEchoAndColourBoundary() {
        XCTAssertEqual(SpeechRequest(text: "Eingabeecho").synthesisText(language: "de"), "Eingabe—Echo")
        XCTAssertEqual(SpeechRequest(text: "Farbumkehr").synthesisText(language: "de"), "Farp—Umkehr")
        XCTAssertEqual(SpeechRequest(text: "Eingabeecho").synthesisText(language: "en"), "Eingabeecho")
        XCTAssertEqual(SpeechRequest(text: "Die Farbumkehr ist aktiv.").synthesisText(language: "de"), "Die Farbumkehr ist aktiv.")
    }

    func testIsolatedUnmerklichKeepsItsSyllables() throws {
        for input in ["unmerklich", "Unmerklich"] {
            let request = try SpeechRequest.parse("<speak xml:lang='de-DE'>\(input)</speak>")
            XCTAssertEqual(request.synthesisText(language: "de", voiceLocale: "de-DE"), "unmärklich")
            XCTAssertEqual(SpeechRequest(text: input).synthesisText(language: "de"), "unmärklich")
        }
        for unchanged in ["Das geschieht fast unmerklich.", "ganz unmerklich", "unmerkliche Änderung", "UNMERKLICH", "un-merklich", "merklich", "unbemerkt", "bemerkenswert"] {
            XCTAssertEqual(SpeechRequest(text: unchanged).synthesisText(language: "de"), unchanged)
        }
        for language in ["en", "fr", "no", "sv"] {
            XCTAssertEqual(SpeechRequest(text: "unmerklich").synthesisText(language: language), "unmerklich")
        }
        let explicit = try SpeechRequest.parse("<speak><say-as interpret-as='characters'>unmerklich</say-as></speak>")
        XCTAssertNotEqual(explicit.synthesisText(language: "de"), "unmärklich")
    }

    func testVerifiedIsolatedLexicalPrompts() throws {
        let pairs = [("ihm", "iehm"), ("Ihm", "iehm"), ("Bindestrich", "Binde-strich"), ("Eintausend", "Ein-tausend"), ("eintausend", "Ein-tausend"), ("Einhundert", "Ein-hundert"), ("einhundert", "Ein-hundert"), ("Claude", "Klohd")]
        for (input, expected) in pairs {
            XCTAssertEqual(SpeechRequest(text: input).synthesisText(language: "de"), expected, input)
            XCTAssertEqual(try SpeechRequest.parse("<speak xml:lang='de-DE'>\(input)</speak>").synthesisText(language: "de", voiceLocale: "de-DE"), expected, input)
            for language in ["en", "fr", "no", "sv"] {
                XCTAssertEqual(SpeechRequest(text: input).synthesisText(language: language), input, input)
            }
            for mode in ["verbatim", "cardinal"] {
                XCTAssertEqual(try SpeechRequest.parse("<speak><say-as interpret-as='\(mode)'>\(input)</say-as></speak>").synthesisText(language: "de"), input)
            }
        }
        for input in ["im", "Im", "ihn", "Ihnen", "Unterstrich", "Unter-strich", "Claudia", "Claud", "Ich gebe ihm das Buch.", "Eintausend Teilnehmer", "Einhundert Euro", "Claude Debussy", "Die Zahlenaussprache ist korrekt.", "Das Zeichen Bindestrich gehört dazu.", "Claude arbeitet heute.", "IHM"] {
            XCTAssertEqual(SpeechRequest(text: input).synthesisText(language: "de"), input)
        }
        let whole = SpeechRequest(text: "Ich gebe ihm das Buch.")
        XCTAssertEqual(whole.speechPart("ihm", sourceOffset: 9).synthesisText(language: "de"), "ihm")
        let split = try SpeechRequest.parse("<speak>Ich gebe <break time='60ms'/>ihm<break time='60ms'/> das Buch.</speak>")
        let parts = split.parts.compactMap { part -> String? in
            guard case .speech(let text, let offset) = part, text == "ihm" else { return nil }
            return split.speechPart(text, sourceOffset: offset).synthesisText(language: "de")
        }
        XCTAssertEqual(parts, ["ihm"])
    }

    func testVerifiedCompoundBoundaries() throws {
        let pairs = [("Milchschokolade", "Mílćhh—Schokolade"), ("Milchschlauch", "Mílćhh—Schlauch"), ("Geräuschschleife", "Geräusch,Schllaìfe"), ("Dateiendung", "Datei Endung")]
        for (input, expected) in pairs {
            XCTAssertEqual(SpeechRequest(text: input).synthesisText(language: "de"), expected, input)
            XCTAssertEqual(try SpeechRequest.parse("<speak xml:lang='de-DE'>\(input)</speak>").synthesisText(language: "de", voiceLocale: "de-DE"), expected)
            for language in ["en", "fr", "no", "sv"] {
                XCTAssertEqual(SpeechRequest(text: input).synthesisText(language: language), input)
            }
            for mode in ["verbatim", "cardinal"] {
                XCTAssertEqual(try SpeechRequest.parse("<speak><say-as interpret-as='\(mode)'>\(input)</say-as></speak>").synthesisText(language: "de"), input)
            }
            let sentence = "Das Wort \(input) steht hier."
            XCTAssertEqual(SpeechRequest(text: sentence).synthesisText(language: "de"), sentence)
            XCTAssertEqual(SpeechRequest(text: sentence).speechPart(input, sourceOffset: 9).synthesisText(language: "de"), input)
        }
        for input in ["Märchen", "Mädchen", "Fläschchen", "Täschchen", "Fröschchen", "Tischchen", "Milchfläschchen", "Milchflasche", "Waschschüssel", "Geräuschschwelle", "Bildschirm", "Kontonummer", "Dateiname", "Texteingabefeld", "Aufzählungszeichen", "Milchschokoladen", "Dateiendungen", "Geräuschschleifen", "Das Fläschchen steht auf dem Tisch."] {
            XCTAssertEqual(SpeechRequest(text: input).synthesisText(language: "de"), input)
        }
    }

    func testGermanSelectedWordKeepsPronunciationAndSelectionCue() throws {
        let pairs = [("ihm", "iehm"), ("Ihm", "iehm"), ("im", "im"), ("Bindestrich", "Binde-strich"), ("Dateiendung", "Datei Endung"), ("Claude", "Klohd"), ("Milchschlauch", "Mílćhh—Schlauch")]
        for (word, expected) in pairs {
            let trailing = word == "Claude" ? "" : "\n"
            let markup = "<speak><prosody pitch='+0.0%' rate='189.99998%' volume='-1.4116213dB'><lang xml:lang='de'><voice name=''>\(word)\(trailing)</voice><voice name=''><break time='500.0ms'/>ausgewählt</voice></lang></prosody></speak>"
            let request = try SpeechRequest.parse(markup)
            XCTAssertEqual(request.parts.count, 3)
            XCTAssertEqual(request.parts[1], .silence(500))
            let phrases = request.parts.compactMap { part -> String? in
                guard case .speech(let text, let offset) = part else { return nil }
                return request.speechPart(text, sourceOffset: offset).synthesisText(language: "de")
            }
            XCTAssertEqual(phrases, [expected, "ausgewählt"], word)
        }
        // No changes for unrelated SSML breaks, ordinary prose, or explicit spelling.
        for markup in ["<speak>ihm<break time='400ms'/>ausgewählt</speak>", "<speak>ihm<break time='500ms'/>gegeben</speak>", "<speak>Ich gebe ihm<break time='500ms'/>ausgewählt</speak>", "<speak><say-as interpret-as='characters'>ihm</say-as><break time='500ms'/>ausgewählt</speak>", "<speak><say-as interpret-as='verbatim'>ihm</say-as><break time='500ms'/>ausgewählt</speak>"] {
            let request = try SpeechRequest.parse(markup)
            let phrases = request.parts.compactMap { part -> String? in
                guard case .speech(let text, let offset) = part else { return nil }
                return request.speechPart(text, sourceOffset: offset).synthesisText(language: "de")
            }
            XCTAssertFalse(phrases.contains("iehm"), markup)
        }
        let foreign = try SpeechRequest.parse("<speak>ihm<break time='500ms'/>ausgewählt</speak>")
        if case .speech(let text, let offset) = foreign.parts[0] {
            XCTAssertEqual(foreign.speechPart(text, sourceOffset: offset).synthesisText(language: "en"), "ihm")
        }
    }

    func testGermanSibilantsAndPlump() throws {
        let pairs = [("Zahlenaussprache", "Zahlen-Aus-schprache"), ("Aussprache", "Aus-schprache"), ("plump", "plumpp"), ("Plump", "plumpp")]
        for (word, expected) in pairs {
            XCTAssertEqual(SpeechRequest(text: word).synthesisText(language: "de"), expected)
            XCTAssertEqual(SpeechRequest(text: word).synthesisText(language: "en"), word)
            let request = try SpeechRequest.parse("<speak>\(word)<break time='500ms'/>ausgewählt</speak>")
            let parts = request.parts.compactMap { part -> String? in
                guard case .speech(let text, let offset) = part else { return nil }
                return request.speechPart(text, sourceOffset: offset).synthesisText(language: "de")
            }
            XCTAssertEqual(parts, [expected, "ausgewählt"], word)
            let literal = try SpeechRequest.parse("<speak><say-as interpret-as='verbatim'>\(word)</say-as></speak>")
            XCTAssertEqual(literal.synthesisText(language: "de"), word)
        }
        for unchanged in ["Das klingt plump.", "Das ist eine plumpe Formulierung.", "Die Zahlenaussprache ist korrekt.", "Die Aussprache ist wichtig.", "Aussprachefehler", "Ausspracheliste", "Ausschprache", "plumpe", "Plumpheit"] {
            XCTAssertEqual(SpeechRequest(text: unchanged).synthesisText(language: "de"), unchanged)
        }
    }

    func testAdditionalVerifiedGermanLexicalPrompts() throws {
        let pairs = [("macOS", "Mac OS"), ("Ausschnitte", "Ausß Schnítte"), ("Fischchen", "Fisch-chjen")]
        for (word, expected) in pairs {
            XCTAssertEqual(SpeechRequest(text: word).synthesisText(language: "de"), expected)
            XCTAssertEqual(SpeechRequest(text: word).synthesisText(language: "en"), word)
            let request = try SpeechRequest.parse("<speak>\(word)<break time='500ms'/>ausgewählt</speak>")
            let parts = request.parts.compactMap { part -> String? in
                guard case .speech(let text, let offset) = part else { return nil }
                return request.speechPart(text, sourceOffset: offset).synthesisText(language: "de")
            }
            XCTAssertEqual(parts, [expected, "ausgewählt"], word)
            let literal = try SpeechRequest.parse("<speak><say-as interpret-as='verbatim'>\(word)</say-as></speak>")
            XCTAssertEqual(literal.synthesisText(language: "de"), word)
        }
        for unchanged in ["macOS-Version", "Ausschnitt", "Die Ausschnitte sind fertig.", "Fisch", "Ein Fischchen schwimmt im Wasser.", "Milchfläschchen", "Fläschchen"] {
            XCTAssertEqual(SpeechRequest(text: unchanged).synthesisText(language: "de"), unchanged)
        }
    }

    func testGermanConfirmedShortPhrases() throws {
        let pairs = [("VoiceOver-Ansage", "VoiceOver An-sa-ge"), ("VoiceOver-Ansage.", "VoiceOver An-sa-ge.")]
        for (phrase, expected) in pairs {
            XCTAssertEqual(SpeechRequest(text: phrase).synthesisText(language: "de"), expected)
            XCTAssertEqual(SpeechRequest(text: phrase).synthesisText(language: "en"), phrase)
            let request = try SpeechRequest.parse("<speak>\(phrase)<break time='500ms'/>ausgewählt</speak>")
            let parts = request.parts.compactMap { part -> String? in
                guard case .speech(let text, let offset) = part else { return nil }
                return request.speechPart(text, sourceOffset: offset).synthesisText(language: "de")
            }
            XCTAssertEqual(parts, [expected, "ausgewählt"], phrase)
            let explicit = try SpeechRequest.parse("<speak><say-as interpret-as='verbatim'>\(phrase)</say-as></speak>")
            XCTAssertEqual(explicit.synthesisText(language: "de"), phrase)
        }
        for unchanged in ["Ansage", "Die VoiceOver-Ansage ist korrekt.", "Geräuschesuche _ Projekt", "Geräuschesuche", "Ich suche in Geräuschesuche _ Ausschnitte.", "VoiceOver-Ansagen", "VoiceOver Ansage."] {
            XCTAssertEqual(SpeechRequest(text: unchanged).synthesisText(language: "de"), unchanged)
        }
    }

    func testGermanMacOSVersionAndWavSuffixPreserveOriginalValues() throws {
        let pairs = [("macOS 27.3.1", "Mac OS 27 Punkt 3 Punkt 1"), ("Mac OS 26.12.2", "Mac OS 26 Punkt 12 Punkt 2"), ("macOS 15.0", "Mac OS 15 Punkt 0"), ("macOS 11.6.10", "Mac OS 11 Punkt 6 Punkt 10"), ("macOS 27.03.1", "Mac OS 27 Punkt 03 Punkt 1"), ("Studio-Warme-Stimme-Take-042.wav", "Studio-Warme-Stimme-Take-042 Punkt Weh Ah Fau"), ("Aufnahme-18.wav", "Aufnahme-18 Punkt Weh Ah Fau"), ("Studio-Take-007.wav", "Studio-Take-007 Punkt Weh Ah Fau"), ("Mischung.wav", "Mischung Punkt Weh Ah Fau"), ("Take-104.WAV", "Take-104 Punkt Weh Ah Fau"), ("Studio_Take_203.Wav", "Studio_Take_203 Punkt Weh Ah Fau")]
        for (input, expected) in pairs {
            XCTAssertEqual(SpeechRequest(text: input).synthesisText(language: "de"), expected, input)
            XCTAssertEqual(SpeechRequest(text: input).synthesisText(language: "en"), input)
            let request = try SpeechRequest.parse("<speak>\(input)<break time='500ms'/>ausgewählt</speak>")
            let parts = request.parts.compactMap { part -> String? in
                guard case .speech(let text, let offset) = part else { return nil }
                return request.speechPart(text, sourceOffset: offset).synthesisText(language: "de")
            }
            XCTAssertEqual(parts, [expected, "ausgewählt"], input)
            let literal = try SpeechRequest.parse("<speak><say-as interpret-as='verbatim'>\(input)</say-as></speak>")
            XCTAssertEqual(literal.synthesisText(language: "de"), input)
        }
        for unchanged in ["iOS 27.3.1", "macOS 27.3.1 installiert", "macOS 27.3.1.", "Version 27.3.1", "27.3.1", "macOS 27.3.1.2", "macOS 27", "1.167.wav", "https://example.com/Datei.wav", "Ordner/Datei.wav", "Datei.wav.bak", "Datei.mp3", "Datei mit Leerzeichen.wav", "Ich öffne Datei.wav.", ".wav", "Datei.wave", "Datei.wav?download=1"] {
            XCTAssertEqual(SpeechRequest(text: unchanged).synthesisText(language: "de"), unchanged)
        }
    }

    func testAdditionalUserVerifiedIsolatedCompoundPrompts() throws {
        let pairs = [("Teststimme", "Tsst–Stímme")]
        for (word, expected) in pairs {
            XCTAssertEqual(SpeechRequest(text: word).synthesisText(language: "de"), expected, word)
            XCTAssertEqual(SpeechRequest(text: word).synthesisText(language: "en"), word)
            let request = try SpeechRequest.parse("<speak>\(word)<break time='500ms'/>ausgewählt</speak>")
            let parts = request.parts.compactMap { part -> String? in
                guard case .speech(let text, let offset) = part else { return nil }
                return request.speechPart(text, sourceOffset: offset).synthesisText(language: "de")
            }
            XCTAssertEqual(parts, [expected, "ausgewählt"], word)
            let literal = try SpeechRequest.parse("<speak><say-as interpret-as='verbatim'>\(word)</say-as></speak>")
            XCTAssertEqual(literal.synthesisText(language: "de"), word)
            let sentence = "Das Wort \(word) steht hier."
            XCTAssertEqual(SpeechRequest(text: sentence).synthesisText(language: "de"), sentence)
            XCTAssertEqual(SpeechRequest(text: sentence).speechPart(word, sourceOffset: 9).synthesisText(language: "de"), word)
        }
        for unchanged in ["Milch", "Stimme", "Teststimmen", "Tsst–Stímme"] {
            XCTAssertEqual(SpeechRequest(text: unchanged).synthesisText(language: "de"), unchanged)
        }
    }

    func testGermanUnderscoreExpansionPreservesExactPhrase() throws {
        let expected = "Geräuschesuche Unterstrich, Ausß Schnítte"
        let inputs = ["Geräuschesuche _ Ausschnitte", "Geräuschesuche Unterstrich Ausschnitte", "Geräuschesuche   Unterstrich    Ausschnitte", "Geräuschesuche   _    Ausschnitte"]
        for input in inputs {
            XCTAssertEqual(SpeechRequest(text: input).synthesisText(language: "de"), expected)
            XCTAssertEqual(SpeechRequest(text: input).synthesisText(language: "en"), input)
            let markup = "<speak><prosody pitch='+0.0%' rate='189.99998%' volume='-1.4116213dB'><lang xml:lang='de'><voice name=''>\(input)\n</voice></lang></prosody></speak>"
            let request = try SpeechRequest.parse(markup)
            XCTAssertEqual(request.synthesisText(language: "de"), expected)
            let selection = try SpeechRequest.parse("<speak>\(input)<break time='500ms'/>ausgewählt</speak>")
            let parts = selection.parts.compactMap { part -> String? in
                guard case .speech(let text, let offset) = part else { return nil }
                return selection.speechPart(text, sourceOffset: offset).synthesisText(language: "de")
            }
            XCTAssertEqual(parts, [expected, "ausgewählt"], input)
            let literal = try SpeechRequest.parse("<speak><say-as interpret-as='verbatim'>\(input)</say-as></speak>")
            XCTAssertEqual(literal.synthesisText(language: "de"), input)
        }
        for unchanged in ["Geräuschesuche _ Projekt", "Geräuschesuche Unterstrich Ausschnitte heute", "Andere Unterstrich Ausschnitte", "Ich suche in Geräuschesuche _ Ausschnitte.", "Geräuschesuche\nUnterstrich Ausschnitte"] {
            XCTAssertEqual(SpeechRequest(text: unchanged).synthesisText(language: "de"), unchanged)
        }
    }

    func testGermanDeselectionUsesAllVerifiedExactPrompts() throws {
        let words = ["ihm", "Ihm", "unmerklich", "Unmerklich", "Bindestrich", "Aussprache", "Zahlenaussprache", "plump", "Eintausend", "Einhundert", "Claude", "macOS", "Ausschnitte", "Fischchen", "Teststimme", "Geräuschschleife", "Dateiendung", "Milchschokolade", "Milchschlauch", "Geräuschesuche   Unterstrich    Ausschnitte", "VoiceOver-Ansage.", "macOS 27.3.1", "Mischung.wav", "im", "Aufzählungszeichen"]
        for word in words {
            let expected = SpeechRequest(text: word).synthesisText(language: "de")
            for role in ["ausgewählt", "nicht ausgewählt", "Nicht ausgewählt"] {
              for (prefix, suffix) in [("", ""), (", ", ""), ("", ","), (", ", ",")] {
                let request = try SpeechRequest.parse("<speak><prosody rate='189.99998%'><lang xml:lang='de'><voice name=''>\(prefix)\(word)\(suffix)\n</voice><voice name=''><break time='500.0ms'/>\(role)</voice></lang></prosody></speak>")
                XCTAssertEqual(request.parts[1], .silence(500))
                let phrases = request.parts.compactMap { part -> String? in
                    guard case .speech(let text, let offset) = part else { return nil }
                    return request.speechPart(text, sourceOffset: offset).synthesisText(language: "de")
                }
                XCTAssertEqual(phrases, [prefix + expected + suffix, role], word)
                if case .speech(let text, let offset) = request.parts[0] {
                    XCTAssertEqual(request.speechPart(text, sourceOffset: offset).synthesisText(language: "en"), prefix + word + suffix)
                }
              }
            }
        }
        for markup in ["<speak>ihm<break time='400ms'/>nicht ausgewählt</speak>", "<speak>ihm<break time='500ms'/>nicht ausgewählt worden</speak>", "<speak><say-as interpret-as='verbatim'>ihm</say-as><break time='500ms'/>nicht ausgewählt</speak>", "<speak>Ich gebe ihm<break time='500ms'/>nicht ausgewählt</speak>"] {
            let request = try SpeechRequest.parse(markup)
            if case .speech(let text, let offset) = request.parts[0] {
                XCTAssertFalse(request.speechPart(text, sourceOffset: offset).synthesisText(language: "de").contains("iehm"), markup)
            }
        }
    }


    func testGermanLexicalPunctuationAndKnownListsPreserveEveryDelimiter() throws {
        let words = ["ihm", "Ihm", "unmerklich", "Unmerklich", "Bindestrich", "Aussprache", "Zahlenaussprache", "plump", "Plump", "Eintausend", "eintausend", "Einhundert", "einhundert", "Claude", "macOS", "Ausschnitte", "Fischchen", "Teststimme", "Geräuschschleife", "Dateiendung", "Milchschokolade", "Milchschlauch", "VoiceOver-Ansage"]
        let edges = [("", ","), (", ", ""), ("", "."), ("", ";"), ("", ":"), ("", "!"), ("", "?"), ("„", "“"), ("»", "«"), ("(", ")"), ("[", "]"), ("{", "}"), ("/", "/"), ("_", "_"), ("*", "*"), ("-", "–"), ("#", "#"), ("@", "@"), ("+", "="), ("€", "%"), ("… ", " …"), ("  ", "  ")]
        for word in words {
            let expected = SpeechRequest(text: word).synthesisText(language: "de")
            for (prefix, suffix) in edges {
                let original = prefix + word + suffix
                let corrected = prefix + expected + suffix
                XCTAssertEqual(SpeechRequest(text: original).synthesisText(language: "de"), corrected, original)
                XCTAssertEqual(SpeechRequest(text: original).synthesisText(language: "en"), original, original)
                let request = try SpeechRequest.parse("<speak><lang xml:lang='de'>\(original)<break time='500ms'/>nicht ausgewählt</lang></speak>")
                let parts = request.parts.compactMap { part -> String? in
                    guard case .speech(let text, let offset) = part else { return nil }
                    return request.speechPart(text, sourceOffset: offset).synthesisText(language: "de")
                }
                XCTAssertEqual(parts, [corrected.trimmingCharacters(in: .whitespacesAndNewlines), "nicht ausgewählt"], original)
            }
        }
        for (original, corrected) in [("ihm, Bindestrich, Teststimme", "iehm, Binde-strich, Tsst–Stímme"), ("ihm Bindestrich Teststimme", "iehm Binde-strich Tsst–Stímme"), ("(ihm)  [Bindestrich]\tTeststimme!", "(iehm)  [Binde-strich]\tTsst–Stímme!"), ("ihm; Bindestrich; Teststimme", "iehm; Binde-strich; Tsst–Stímme"), ("ihm,\nBindestrich,\nTeststimme", "iehm,\nBinde-strich,\nTsst–Stímme"), ("ihm\nBindestrich\nTeststimme", "iehm\nBinde-strich\nTsst–Stímme"), ("(ihm, Bindestrich, Teststimme,)", "(iehm, Binde-strich, Tsst–Stímme,)"), ("ihm, \nBindestrich, \nTeststimme,", "iehm, \nBinde-strich, \nTsst–Stímme,")] {
            XCTAssertEqual(SpeechRequest(text: original).synthesisText(language: "de"), corrected)
            XCTAssertEqual(SpeechRequest(text: original).synthesisText(language: "en"), original)
            let selection = try SpeechRequest.parse("<speak>\(original)<break time='500ms'/>ausgewählt</speak>")
            if case .speech(let text, let offset) = selection.parts[0] {
                XCTAssertEqual(selection.speechPart(text, sourceOffset: offset).synthesisText(language: "de"), corrected)
            }
        }
        for unchanged in ["Ich gebe ihm das Buch.", "Ich sage ihm: Bindestrich.", "Er sagt, ihm gehe es gut.", "Dateiendungen", "Teststimme.wav.bak", "ihm@example.com", "ihm/Bindestrich", "Ordner/Teststimme", "https://example.com/Claude", "macOS 27.3.1.", "Ihm2", "Aussprache-Fehler", "1. Januar", "4,50 Euro", "Version 2.0.13"] {
            // Some established number rules may apply independently. Test only lexical matching here.
            XCTAssertNil(GermanPronunciation.isolatedPrompt(unchanged), unchanged)
        }
        let literal = try SpeechRequest.parse("<speak><say-as interpret-as='verbatim'>ihm,</say-as></speak>")
        XCTAssertEqual(literal.synthesisText(language: "de"), "ihm,")
    }

}
