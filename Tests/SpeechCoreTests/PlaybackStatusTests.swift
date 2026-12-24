import XCTest
import PhononTTS
@testable import SpeechCore

final class PlaybackStatusTests: XCTestCase {
    func testReportsOnlySuccessfulRoutePerModel() throws {
        let suite = "test-" + UUID().uuidString
        let prefs = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        let status = PlaybackStatus(defaults: prefs)
        XCTAssertNil(status.label(pack: "nl", imported: false))
        status.record(.neuralEngine, pack: "nl", imported: false)
        status.record(.cpu, pack: nil, imported: false)
        status.record(.cpu, pack: "nl", imported: true)
        XCTAssertEqual(status.label(pack: "nl", imported: false), "Core ML (CPU and Neural Engine)")
        XCTAssertEqual(status.label(pack: nil, imported: false), "Core ML (CPU only)")
        XCTAssertEqual(status.label(pack: "nl", imported: true), "CPU")
        status.record(.cpu, pack: "nl", imported: false)
        XCTAssertEqual(status.label(pack: "nl", imported: false), "CPU")
        status.clear(pack: "nl")
        XCTAssertNil(status.label(pack: "nl", imported: false))
        XCTAssertNil(status.label(pack: "nl", imported: true))
        XCTAssertNotNil(status.label(pack: nil, imported: false))
    }
}
