import XCTest
@testable import SpeechCore

final class AppleSpellingTests: XCTestCase {
    func testKoreanEmojiNames() throws {
        XCTAssertEqual(SpeechRequest(text: "😀").synthesisText(language: "ar"), "وجه بابتسامة عريضة")
        XCTAssertEqual(SpeechRequest(text: "😀").synthesisText(language: "fi"), "leveä hymy")
        XCTAssertEqual(SpeechRequest(text: "😀").synthesisText(language: "hi"), "दाँत दिखाता चेहरा")
        XCTAssertEqual(SpeechRequest(text: "😀").synthesisText(language: "it"), "faccina con un gran sorriso")
        XCTAssertEqual(SpeechRequest(text: "😀").synthesisText(language: "ja"), "にっこり笑う")
        XCTAssertEqual(SpeechRequest(text: "😀").synthesisText(language: "ko"), "활짝 웃는 얼굴")
        XCTAssertEqual(SpeechRequest(text: "😀").synthesisText(language: "nl"), "grijnzend gezicht")
        XCTAssertEqual(SpeechRequest(text: "😀").synthesisText(language: "no"), "glisefjes")
        XCTAssertEqual(SpeechRequest(text: "😀").synthesisText(language: "pl"), "szeroko uśmiechnięta twarz")
        XCTAssertEqual(SpeechRequest(text: "😀").synthesisText(language: "sv"), "ansikte med stort leende")
        XCTAssertEqual(SpeechRequest(text: "🕳").synthesisText(language: "ko"), "구멍")
        XCTAssertEqual(SpeechRequest(text: "🕳️").synthesisText(language: "ko"), "구멍")
        for (input, expected) in [("😀", "활짝 웃는 얼굴"), ("❤️", "빨간색 하트"),
                                  ("👩🏽‍💻", "여자 기술 전문가: 갈색 피부"), ("🇰🇷", "깃발: 대한민국"),
                                  ("1️⃣", "키 캡: 1"), ("안녕😀오늘", "안녕 활짝 웃는 얼굴 오늘"),
                                  ("😀👍🏽", "활짝 웃는 얼굴 올린 엄지: 갈색 피부")] {
            let echo = SpeechRequest(text: input)
            XCTAssertEqual(echo.synthesisText(language: "ko"), expected)
            XCTAssertEqual(echo.synthesisText(language: "en"), input)
        }
        let marked = try SpeechRequest.parse("<speak><say-as interpret-as='characters'>❤️</say-as></speak>")
        XCTAssertEqual(marked.synthesisText(language: "ko"), "빨간색 하트")
        for text in ["한글 © 1 * #", "활짝 웃는 얼굴", "한글", "♥︎"] {
            XCTAssertEqual(SpeechRequest(text: text).synthesisText(language: "ko"), text)
        }
    }

    func testArabicCharacterMarksAndEcho() throws {
        let samples = [("بَ", "بَاء فَتْحَة"), ("بِ", "بَاء كَسْرَة"), ("بُ", "بَاء ضَمَّة"),
                       ("بّ", "بَاء شَدَّة"), ("بٌ", "بَاء تَنْوِين الضَّمّ"), ("بْ", "بَاء سُكُون"),
                       ("بًّ", "بَاء شَدَّة تَنْوِين الفَتْح"), ("بِّ", "بَاء شَدَّة كَسْرَة"),
                       ("ٍ", "تَنْوِين الكَسْر"), ("ر", "رَاء")]
        for (glyph, expected) in samples {
            let echo = SpeechRequest(text: glyph)
            let spelled = try SpeechRequest.parse("<speak><say-as interpret-as='characters'>\(glyph)</say-as></speak>")
            for request in [echo, spelled] {
                XCTAssertEqual(request.synthesisText(language: "ar"), expected + "!")
                XCTAssertEqual(request.synthesisText(language: "en"), glyph)
            }
        }
        for word in ["كَتَبَ", "بَ بِ بُ بّ بٌ", "رَحْمَةٌ", "بَاب", "بَٰ"] {
            XCTAssertEqual(SpeechRequest(text: word).synthesisText(language: "ar"), word)
        }
    }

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

    func testArabicTypingEchoAndSpellingNameTheTwoLetterForms() throws {
        let taa = "\u{062A}\u{064E}\u{0627}\u{0621}\u{0652} \u{0645}\u{064E}\u{0631}\u{0652}\u{0628}\u{064F}\u{0648}\u{0637}\u{064E}\u{0629}!"
        let alif = "\u{0623}\u{064E}\u{0644}\u{0650}\u{0641}\u{0652} \u{0645}\u{064E}\u{0642}\u{0652}\u{0635}\u{064F}\u{0648}\u{0631}\u{064E}\u{0629}!"
        for (letter, name) in [("\u{0629}", taa), ("\u{0649}", alif)] {
            let echo = try SpeechRequest.parse("<speak>\(letter)</speak>")
            XCTAssertEqual(echo.synthesisText(language: "ar"), name)
            XCTAssertEqual(echo.synthesisText(language: "en"), letter)
            let word = "\u{0645}\u{0639}\(letter)"
            XCTAssertEqual(SpeechRequest(text: word).synthesisText(language: "ar"), word)
        }
        let spell = try SpeechRequest.parse("<speak><say-as interpret-as='characters'>\u{0629}\u{0649}</say-as></speak>")
        XCTAssertEqual(spell.synthesisText(language: "ar"), "\(taa) \(alif)")
    }

    func testArabicTypingEchoAndSpellingNameHamzaOnTheLine() throws {
        let glyph = "\u{0621}"
        let name = "\u{0647}\u{064E}\u{0645}\u{0652}\u{0632}\u{064E}\u{0629} \u{0639}\u{064E}\u{0644}\u{064E}\u{0649} \u{0627}\u{0644}\u{0633}\u{0651}\u{064E}\u{0637}\u{0652}\u{0631}!"
        let echo = try SpeechRequest.parse("<speak> \(glyph) </speak>")
        let marked = try SpeechRequest.parse("<speak><say-as interpret-as='characters'>\(glyph)</say-as></speak>")
        XCTAssertEqual(echo.synthesisText(language: "ar"), name)
        XCTAssertEqual(marked.synthesisText(language: "ar"), name)
        XCTAssertEqual(echo.synthesisText(language: "en"), glyph)
        let word = SpeechRequest(text: "\u{0634}\u{064A}\u{0621}")
        XCTAssertEqual(word.synthesisText(language: "ar"), word.text)
    }

    func testArabicTypingEchoNamesHamzaAboveAlifWithoutRewritingProse() throws {
        let character = "\u{0623}"
        let expected = "\u{0647}\u{064E}\u{0645}\u{0652}\u{0632}\u{064E}\u{0629} \u{0641}\u{064E}\u{0648}\u{0652}\u{0642}\u{064E} \u{0627}\u{0644}\u{0623}\u{064E}\u{0644}\u{0650}\u{0641}!"
        let marked = try SpeechRequest.parse("<speak><say-as interpret-as='characters'>\(character)</say-as></speak>")
        XCTAssertEqual(marked.synthesisText(language: "ar"), expected)
        let decomposed = try SpeechRequest.parse("<speak> \u{0627}\u{0654} </speak>")
        XCTAssertEqual(decomposed.synthesisText(language: "ar"), expected)
        let prose = SpeechRequest(text: "\u{0623}\u{0633}\u{062A}\u{0627}\u{0630} \(character)")
        XCTAssertEqual(prose.synthesisText(language: "ar"), prose.text)
        XCTAssertEqual(SpeechRequest(text: character).synthesisText(language: "en"), character)
    }
}
