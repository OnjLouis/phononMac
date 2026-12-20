import Foundation
import XCTest
@testable import SpeechCore

final class VolumeBoostTests: XCTestCase {
    func testPreferenceIsOptInAndAppliesToTheNextRequest() throws {
        let suite = "PhononMac.VolumeBoostTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let request = try SpeechRequest.parse("<speak><prosody volume='63%'>Test.</prosody></speak>")
        XCTAssertFalse(request.withVolumeBoostPreference(defaults).volumeBoost)
        defaults.set(true, forKey: SpeechRequest.volumeBoostKey)
        let boosted = request.withVolumeBoostPreference(defaults)
        XCTAssertTrue(boosted.volumeBoost)
        XCTAssertEqual(boosted.volume, request.volume)
        defaults.set(false, forKey: SpeechRequest.volumeBoostKey)
        XCTAssertFalse(request.withVolumeBoostPreference(defaults).volumeBoost)
        XCTAssertTrue(boosted.volumeBoost)
    }

    func testBoundedGain() {
        XCTAssertEqual(SpeechProcessor.boostedSample(0.2), 0.3, accuracy: 0.00001)
        XCTAssertEqual(SpeechProcessor.boostedSample(0), 0)
        XCTAssertEqual(SpeechProcessor.boostedSample(.infinity), 0)
        var previous: Float = 0
        for i in 0...32768 {
            let sample = Float(i) / 32768
            let boosted = SpeechProcessor.boostedSample(sample)
            XCTAssertGreaterThanOrEqual(boosted, previous)
            XCTAssertLessThanOrEqual(boosted, 0.891251)
            XCTAssertEqual(SpeechProcessor.boostedSample(-sample), -boosted)
            previous = boosted
        }
    }

    func testStreamingKeepsLengthPauseAndMute() throws {
        let voiced = (0..<4800).map { sin(Float($0) * 0.063) * 0.2 }
        let input = voiced + Array(repeating: Float(0), count: 7200) + voiced
        func render(volume: Float, boost: Bool) throws -> [Float] {
            let processor = try SpeechProcessor(rate: 1.2, pitch: 1, volume: volume,
                                                volumeBoost: boost, pauseLength: .shorter)
            var output = [Float]()
            for start in stride(from: 0, to: input.count, by: 341) {
                output += processor.process(Array(input[start..<min(start + 341, input.count)]))
            }
            return output + processor.finish()
        }
        let plain = try render(volume: 1, boost: false)
        XCTAssertFalse(plain.isEmpty)
        XCTAssertEqual(plain.map(SpeechProcessor.boostedSample), try render(volume: 1, boost: true))
        let muted = try render(volume: 0, boost: true)
        XCTAssertFalse(muted.isEmpty)
        XCTAssertTrue(muted.allSatisfy { $0 == 0 })
    }
}
