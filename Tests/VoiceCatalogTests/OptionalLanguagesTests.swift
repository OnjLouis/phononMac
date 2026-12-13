import XCTest
import SpeechCore
@testable import VoiceCatalog

final class OptionalLanguagesTests: XCTestCase {
    func testRawCheckpointHasAnInternalDefaultVoice() {
        let italian = LanguagePack.catalogue.first { $0.id == "it" }!
        let names = italian.voices
        XCTAssertTrue(italian.accepts(languages: ["it"], voices: names + ["default"]))
        XCTAssertTrue(italian.accepts(languages: ["it"], voices: names))
        XCTAssertFalse(italian.accepts(languages: ["it"], voices: Array(names.dropLast()) + ["default"]))
        XCTAssertFalse(italian.accepts(languages: ["it"], voices: names + ["unexpected"]))
        XCTAssertFalse(italian.accepts(languages: ["en"], voices: names))
        XCTAssertEqual(OptionalLanguages.voices.count, 58)
        XCTAssertEqual(Set(OptionalLanguages.voices.map(\.id)).count, 58)
    }
}
