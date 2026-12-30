import XCTest
@testable import SpeechCore

final class StatusNumberTests: XCTestCase {
    func testFrenchListPositionsAreSpokenOnceAsCardinals() throws {
        for (input, expected) in [
            ("11 sur 33", "onze sur trente-trois"),
            ("33 sur 33", "trente-trois sur trente-trois"),
            ("101 sur 111", "cent un, sur cent onze"),
            ("999 sur 1000", "neuf cent quatre-vingt-dix-neuf, sur mille"),
            ("21\u{00A0}sur\u{202F}21.", "vingt et un sur vingt et un."),
            ("71 sur 77", "soixante et onze sur soixante-dix-sept"),
            ("0 sur 10", "zéro sur dix")
        ] {
            let request = try SpeechRequest.parse("<speak>\(input)</speak>")
            XCTAssertEqual(request.synthesisText(language: "fr", voiceLocale: "fr-FR"), expected, input)
        }
        for untouched in ["01 sur 33", "11 sur 033", "11/33", "11 sur 33 sur 33", "11 sur 33.txt",
                          "chapitre 11 sur 33", "11 sur 33 éléments", "11 sur 0", "34 sur 33", "3,5 sur 10"] {
            XCTAssertEqual(SpeechRequest(text: untouched).synthesisText(language: "fr"), untouched)
        }
        for other in ["ar","de","en","es","fi","hi","it","ja","ko","nl","no","pl","pt","sv"] {
            XCTAssertEqual(SpeechRequest(text: "11 sur 33").synthesisText(language: other), "11 sur 33")
        }
        let explicit = try SpeechRequest.parse("<speak><say-as interpret-as='date'>11 sur 33</say-as></speak>")
        XCTAssertEqual(explicit.synthesisText(language: "fr"), "11 sur 33")
    }

    func testGermanListPositionsUseCardinalWords() throws {
        let examples = [
            ("1 von 2", "eins von zwei"),
            ("2 von 2", "zwei von zwei"),
            ("11 von 33", "elf von dreiunddreißig"),
            ("42 von 73", "zweiundvierzig von dreiundsiebzig"),
            ("0 von 10", "null von zehn"),
            ("1\u{00A0}von\u{202F}2.", "eins von zwei."),
            ("Aufzählungszeichen Erster Listeneintrag 1 von 2", "Aufzählungszeichen Erster Listeneintrag eins von zwei"),
            ("Aufzählungszeichen Erster Listeneintrag 2 von 2", "Aufzählungszeichen Erster Listeneintrag zwei von zwei"),
            ("1. Erster nummerierter Eintrag 1 von 2", "1. Erster nummerierter Eintrag eins von zwei"),
            ("Dokument 7 von 9", "Dokument sieben von neun")
        ]
        for (input, expected) in examples {
            let request = try SpeechRequest.parse("<speak xml:lang='de-DE'>\(input)</speak>")
            XCTAssertEqual(request.synthesisText(language: "de", voiceLocale: "de-DE"), expected, input)
            XCTAssertEqual(SpeechRequest(text: input).synthesisText(language: "de"), expected, input)
        }
        for untouched in ["01 von 2", "1 von 02", "2 von 1", "1 von 0", "1/2", "1,2 von 3", "1.2 von 3",
                          "1 von 2.wav", "1 von 2 Dateien", "AB-42 von 73", "https://example.org/1 von 2", "1 von 2 von 3",
                          "1. Januar 2027", "Erster Listeneintrag eins von zwei"] {
            XCTAssertEqual(SpeechRequest(text: untouched).synthesisText(language: "de"), untouched)
        }
        for language in ["en", "fr", "no", "sv", "nl", "ja"] {
            XCTAssertEqual(SpeechRequest(text: "1 von 2").synthesisText(language: language), "1 von 2")
        }
        let explicit = try SpeechRequest.parse("<speak><say-as interpret-as='date'>1 von 2</say-as></speak>")
        XCTAssertEqual(explicit.synthesisText(language: "de"), "1 von 2")
        let split = try SpeechRequest.parse("<speak xml:lang='de-DE'>Aufzählungszeichen Eintrag<break time='90ms'/>1 von 2</speak>")
        let prompts = split.parts.compactMap { part -> String? in
            guard case .speech(let text, let offset) = part else { return nil }
            return split.speechPart(text, sourceOffset: offset).synthesisText(language: "de", voiceLocale: "de-DE")
        }
        XCTAssertEqual(prompts, ["Aufzählungszeichen Eintrag", "eins von zwei"])

    }

    func testGermanStandaloneCalendarDaysAndOrdinalLabels() throws {
        let examples = [
            ("1. Januar", "Erster Januar"),
            ("3. Februar", "Dritter Februar"),
            ("7. März", "Siebter März"),
            ("8. April", "Achter April"),
            ("21. Mai", "Einundzwanzigster Mai"),
            ("31. Dezember", "Einunddreißigster Dezember"),
            ("1. Kapitel", "Erstes Kapitel"),
            ("1. Datei", "Erste Datei"),
            ("1. Absatz", "Erster Absatz"),
            ("2. Kapitel", "Zweites Kapitel"),
            ("3. Datei", "Dritte Datei"),
            ("42. Absatz", "Zweiundvierzigster Absatz")
        ]
        for (input, expected) in examples {
            let request = try SpeechRequest.parse("<speak xml:lang='de-DE'>\(input)</speak>")
            XCTAssertEqual(request.synthesisText(language: "de", voiceLocale: "de-DE"), expected, input)
            XCTAssertEqual(SpeechRequest(text: input).synthesisText(language: "de"), expected, input)
        }
        for unchanged in ["1. Öffne das Dokument.", "Am 1. Januar beginnt das Jahr.",
                          "Der 1. Take ist fertig.", "1. Januar 2027", "1. Januar.txt", "31. Februar", "31. April", "0. Januar",
                          "101. Kapitel", "1.1 Kapitel", "1. Datei.wav", "1. Absatz der Erklärung", "Erster Januar"] {
            XCTAssertEqual(SpeechRequest(text: unchanged).synthesisText(language: "de"), unchanged)
        }
        for language in ["en", "fr", "no", "sv", "nl", "ja"] {
            XCTAssertEqual(SpeechRequest(text: "1. Januar").synthesisText(language: language), "1. Januar")
        }
        let explicit = try SpeechRequest.parse("<speak><say-as interpret-as='characters'>1. Januar</say-as></speak>")
        XCTAssertNotEqual(explicit.synthesisText(language: "de"), "Erster Januar")
    }

    func testBareEnglishDigitsUseTheSamePromptsAsCharacterReading() throws {
        for locale in ["en-GB", "en-US"] {
            for (digit, word) in ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"].enumerated() {
                let raw = String(digit)
                XCTAssertEqual(SpeechRequest(text: raw).synthesisText(language: "en", voiceLocale: locale),
                               word + "!", raw)
                let cardinal = try SpeechRequest.parse("<speak><say-as interpret-as='cardinal'>\(raw)</say-as></speak>")
                XCTAssertEqual(cardinal.synthesisText(language: "en", voiceLocale: locale), word + "!", raw)
            }
        }
        for value in ["1.0", "1,000", "A1", "1 of 7", "£1", "1%", "12:01", "Day 1"] {
            XCTAssertEqual(SpeechRequest(text: value).synthesisText(language: "en", voiceLocale: "en-GB"), value)
        }
        let date = try SpeechRequest.parse("<speak><say-as interpret-as='date'>1</say-as></speak>")
        XCTAssertEqual(date.synthesisText(language: "en", voiceLocale: "en-GB"), "1")
        XCTAssertEqual(SpeechRequest(text: "1").synthesisText(language: "no"), "\u{00E9}n")
    }

    func testExplicitBreakDoesNotDependOnReadingFallback() throws {
        let request = try SpeechRequest.parse("<speak>A<break time='90ms'/>Alpha</speak>")
        XCTAssertTrue(request.needsPhraseRendering(readingFallback: false))
        XCTAssertTrue(request.needsPhraseRendering(readingFallback: true))
        XCTAssertEqual(request.parts.count, 3)
        if case .silence(let duration) = request.parts[1] {
            XCTAssertEqual(duration, 90)
        } else {
            XCTFail("Expected the actual spoken letter and hint to be separated by a pause")
        }
        XCTAssertFalse(SpeechRequest(text: "Ordinary text").needsPhraseRendering(readingFallback: false))
    }

    func testWordNavigationClockFragmentsKeepTheNumberRules() throws {
        for text in [":47", "47:", " 16: "] {
            let request = try SpeechRequest.parse("<speak>\(text)</speak>")
            let number = text.filter(\.isNumber)
            XCTAssertEqual(request.synthesisText(language: "en", voiceLocale: "en-GB"), number, text)
        }
        XCTAssertEqual(SpeechRequest(text: ":47").synthesisText(language: "fr", voiceLocale: "fr-FR"), "quarante-sept")
        for text in ["16:47", "16:47:00", "Time: 16:47", "Version 47:", ":60", "::47", ":47:", ":104"] {
            XCTAssertEqual(SpeechRequest(text: text).synthesisText(language: "en"), text)
        }
        let spelling = try SpeechRequest.parse("<speak><say-as interpret-as='characters'>:47</say-as></speak>")
        XCTAssertEqual(spelling.synthesisText(language: "en"), ": four! seven!")
    }

    func testNorwegianStatusBarPrompts() throws {
        XCTAssertEqual(SpeechRequest(text: "13:25").synthesisText(language: "no", voiceLocale: "nb-NO"),
                       "tretten tjuefem")
        XCTAssertEqual(SpeechRequest(text: "13:04").synthesisText(language: "no"), "tretten null fire")
        XCTAssertEqual(SpeechRequest(text: "Batteri: 34 %").synthesisText(language: "no"), "Batteri: trettifire prosent")
        XCTAssertEqual(SpeechRequest(text: "4 av 5 stolper").synthesisText(language: "no"), "fire av fem stolper")
        let request = try SpeechRequest.parse("<speak>34</speak>")
        XCTAssertEqual(request.synthesisText(language: "no"), "trettifire")
    }

    func testEveryShippedNonEnglishLanguageSpellsStatusNumbersInItsOwnLocale() {
        let expected: [String: String] = [
            "ar": "\u{062B}\u{0644}\u{0627}\u{062B}\u{0629} \u{0639}\u{0634}\u{0631}",
            "de": "dreizehn", "es": "trece", "fi": "kolmetoista", "fr": "treize",
            "hi": "\u{0924}\u{0947}\u{0930}\u{0939}", "it": "tredici",
            "ja": "\u{5341}\u{4E09}", "ko": "\u{C2ED}\u{C0BC}", "nl": "dertien",
            "no": "tretten", "pl": "trzyna\u{015B}cie", "pt": "treze", "sv": "tretton",
        ]
        for (language, word) in expected {
            XCTAssertEqual(SpeechRequest(text: "13").synthesisText(language: language), word, language)
            let percent = SpeechRequest(text: "13%").synthesisText(language: language)
            XCTAssertTrue(percent.hasPrefix(word), language)
            XCTAssertFalse(percent.unicodeScalars.contains { $0.properties.numericType == .decimal }, language)
            let time = SpeechRequest(text: "13:25").synthesisText(language: language)
            XCTAssertTrue(time.hasPrefix(word), language)
            XCTAssertFalse(time.unicodeScalars.contains { $0.properties.numericType == .decimal }, language)
        }
        XCTAssertEqual(SpeechRequest(text: "13:25").synthesisText(language: "en", voiceLocale: "en-GB"), "13:25")
        XCTAssertEqual(SpeechRequest(text: "13:25").synthesisText(language: "en", voiceLocale: "en-US"), "13:25")
    }

    func testConservativeBoundaries() throws {
        for input in ["v2.0.6", "document.txt", "AB-34", "034", "3,14", "13.25", "2026-12-21",
                      "https://example.org/13:25", "Chapter 13:25", "24:61", "34%20", "Muster 105"] {
            XCTAssertEqual(SpeechRequest(text: input).synthesisText(language: "no"), input)
        }
        let date = try SpeechRequest.parse("<speak><say-as interpret-as='date'>13</say-as></speak>")
        XCTAssertEqual(date.synthesisText(language: "no"), "13")
        let spell = try SpeechRequest.parse("<speak><say-as interpret-as='characters'>13</say-as></speak>")
        XCTAssertEqual(spell.synthesisText(language: "no"), "en! tre!")
    }

    func testScriptDigitsAndPercentGlyphs() {
        XCTAssertEqual(SpeechRequest(text: "\u{FF13}\u{FF14}\u{FF05}").synthesisText(language: "ja"),
                       "\u{4E09}\u{5341}\u{56DB}\u{30D1}\u{30FC}\u{30BB}\u{30F3}\u{30C8}")
        XCTAssertFalse(SpeechRequest(text: "\u{0663}\u{0664}\u{066A}\u{061C}").synthesisText(language: "ar").contains(where: \.isNumber))
    }

    func testRegionalPortugueseAndStatusBoundaries() {
        let request = SpeechRequest(text: "16")
        XCTAssertEqual(request.synthesisText(language: "pt", voiceLocale: "pt-BR"), "dezesseis")
        XCTAssertEqual(request.synthesisText(language: "pt", voiceLocale: "pt-PT"), "dezasseis")
        XCTAssertEqual(request.synthesisText(language: "pt", voiceLocale: "en-US"), "dezasseis")
        XCTAssertEqual(SpeechRequest(text: "13:04:09").synthesisText(language: "no"), "tretten null fire null ni")
        XCTAssertEqual(SpeechRequest(text: "Batteri: 34 prosent").synthesisText(language: "no"), "Batteri: trettifire prosent")
        XCTAssertEqual(SpeechRequest(text: "123%").synthesisText(language: "no"), "123%")
    }
}
