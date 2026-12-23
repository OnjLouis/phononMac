import XCTest
@testable import SpeechCore

final class ReadingFallbackTests: XCTestCase {
    func testArabicAndEnglishRunsPreserveTextAndUTF16Offsets() {
        let input = "📖 Hello, سَلَام، Windows."
        let parts = ReadingFallback.runs(input, primary: "en", fallback: "ar")
        XCTAssertEqual(parts.map(\.text), ["📖 Hello, ", "سَلَام، ", "Windows."])
        XCTAssertEqual(parts.map(\.usesFallback), [false, true, false])
        XCTAssertEqual(parts.map(\.offset), [0, "📖 Hello, ".utf16.count, "📖 Hello, سَلَام، ".utf16.count])
    }

    func testLettersSwitchBothWaysButNeutralTextAndUnsupportedPairsDoNot() {
        XCTAssertTrue(ReadingFallback.runs("أ", primary: "en", fallback: "ar")[0].usesFallback)
        XCTAssertTrue(ReadingFallback.runs("A", primary: "ar", fallback: "en")[0].usesFallback)
        for (text, primary, fallback) in [("42!", "en", "ar"), ("Olá", "en", "pt"), ("שלום", "en", "ar")] {
            let result = ReadingFallback.runs(text, primary: primary, fallback: fallback)
            XCTAssertEqual(result.map(\.text), [text])
            XCTAssertFalse(result[0].usesFallback)
        }
    }

    func testSplitPreservesSpellingAndRate() throws {
        let request = try SpeechRequest.parse("<speak><prosody rate='150%'>A <say-as interpret-as='characters'>أ</say-as></prosody></speak>")
        let pieces = ReadingFallback.runs(request.text, primary: "en", fallback: "ar")
        let arabic = try XCTUnwrap(pieces.last)
        let split = request.speechPart(arabic.text, sourceOffset: arabic.offset)
        XCTAssertEqual(split.text, "أ")
        XCTAssertEqual(split.rate, 1.5)
        XCTAssertNotEqual(split.synthesisText(language: "ar"), split.text)
    }

    func testTaggedArabicNumbersSwitchButEnglishRootStillAllowsScriptDetection() throws {
        let request = try SpeechRequest.parse("""
            <speak xml:lang="en-GB">📖 Balance <lang xml:lang="ar-SA">42.</lang> Next مرحبا. Done.</speak>
            """)
        let parts = request.readingRuns(request.text, sourceOffset: 0, primary: "en", fallback: "ar")
        XCTAssertEqual(parts.map(\.usesFallback), [false, true, false, true, false])
        XCTAssertEqual(parts.filter(\.usesFallback).map { $0.text.trimmingCharacters(in: .whitespaces) }, ["42.", "مرحبا."])
        XCTAssertEqual(parts.map(\.text).joined(), request.text)
        XCTAssertEqual(parts[1].offset, "📖 Balance ".utf16.count)
    }

    func testNestedLanguageEndsAndExplicitPrimaryOverridesScript() throws {
        let request = try SpeechRequest.parse("""
            <speak><lang xml:lang="ar-001">42 <prosody xml:lang="en-GB">مرحبا</prosody> 53</lang> done.</speak>
            """)
        let parts = request.readingRuns(request.text, sourceOffset: 0, primary: "en", fallback: "ar")
        XCTAssertEqual(parts.map(\.usesFallback), [true, false, true, false])
        XCTAssertEqual(parts.map { $0.text.trimmingCharacters(in: .whitespaces) }, ["42", "مرحبا", "53", "done."])
        XCTAssertEqual(parts.map(\.text).joined(), request.text)
    }

    func testNeutralRequestUsesRootLanguageOnlyWhenItMatchesTheFallback() throws {
        let request = try SpeechRequest.parse("<speak xml:lang='en-US'>42.</speak>")
        XCTAssertTrue(request.readingRuns(request.text, sourceOffset: 0, primary: "ar", fallback: "en")[0].usesFallback)
        XCTAssertFalse(request.readingRuns(request.text, sourceOffset: 0, primary: "en", fallback: "ar")[0].usesFallback)
    }

    func testLanguageTagsSurvivePausesAndPreserveSpellingOffsets() throws {
        let request = try SpeechRequest.parse("""
            <speak>  📖 Hello <lang xml:lang="ar-001">42<break time="80ms"/><say-as interpret-as="characters">أ</say-as></lang> done.</speak>
            """)
        let routed = request.parts.flatMap { part -> [ReadingFallback.Run] in
            guard case .speech(let text, let offset) = part else { return [] }
            return request.readingRuns(text, sourceOffset: offset, primary: "en", fallback: "ar")
        }
        XCTAssertEqual(routed.map(\.usesFallback), [false, true, true, false])
        XCTAssertTrue(request.parts.contains { if case .silence = $0 { return true }; return false })
    }

    func testInstalledLanguagesCanUseTagsWithoutGuessingSharedScripts() throws {
        let request = try SpeechRequest.parse("<speak>Hello <lang xml:lang='de-DE'>Guten Morgen</lang> again.</speak>")
        let parts = request.readingRuns(request.text, sourceOffset: 0, primary: "en", fallback: "de")
        XCTAssertEqual(parts.map(\.usesFallback), [false, true, false])
        XCTAssertEqual(parts.filter(\.usesFallback).first?.text.trimmingCharacters(in: .whitespaces), "Guten Morgen")
        XCTAssertFalse(ReadingFallback.runs("Guten Morgen", primary: "en", fallback: "de")[0].usesFallback)
        for (primary, fallback, word) in [("sv", "ja", "こんにちは"), ("fr", "hi", "नमस्ते"),
                                          ("pl", "ko", "안녕하세요"), ("ja", "ar", "مرحبا")] {
            XCTAssertTrue(ReadingFallback.runs(word, primary: primary, fallback: fallback)[0].usesFallback)
        }
        XCTAssertFalse(ReadingFallback.supports(primary: "nb-NO", fallback: "no"))
    }
}
