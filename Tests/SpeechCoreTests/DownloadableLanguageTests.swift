import Foundation
import Synchronization
import XCTest
@testable import SpeechCore

final class DownloadableLanguageTests: XCTestCase {
    func testInventory() {
        XCTAssertEqual(LanguagePack.catalogue.count, 10)
        XCTAssertEqual(LanguagePack.catalogue.reduce(0) { $0 + $1.voices.count }, 58)
        XCTAssertTrue(LanguagePack.catalogue.allSatisfy { $0.digest.count == 64 && $0.url.scheme == "https" })
    }

    func testRealPackSpeechAndRemoval() async throws {
        guard let fixtures = ProcessInfo.processInfo.environment["PHONON_PACK_FIXTURES"] else {
            throw XCTSkip("Raw checkpoint fixtures were not supplied")
        }
        let root = URL(fileURLWithPath: fixtures, isDirectory: true).appendingPathComponent("lab-\(UUID())")
        let store = LanguagePackStore(root: root)
        defer { try? FileManager.default.removeItem(at: root) }
        for pack in LanguagePack.catalogue {
            let source = URL(fileURLWithPath: fixtures).appendingPathComponent("phonon-\(pack.id).zip")
            try await store.install(pack, archive: source) { models in
                try await PackAcceleration.prepare(pack, in: models, sample: "123")
                let start = ContinuousClock.now
                let engine = NativeEngine(models: models, language: pack.id, checkpoint: true)
                let info = try await engine.ready()
                XCTAssertTrue(pack.accepts(languages: info.languages, voices: info.voices))
                let open = start.duration(to: .now)
                let peak = Mutex(Float.zero)
                let request = SpeechRequest(text: "Phonon")
                for voice in pack.voices {
                    peak.withLock { $0 = 0 }
                    let stats = try await engine.speak(request, voice: voice, language: pack.id) { frames in
                        peak.withLock { current in
                            for sample in frames where sample.isFinite { current = max(current, abs(sample)) }
                        }
                    }
                    XCTAssertEqual(stats.computeUnit, .neuralEngine, voice)
                    guard peak.withLock({ $0 > 0.001 }), stats.audioSeconds > 0.08 else { throw LanguagePackError.speech }
                    print("PHONON_MAC_PACK \(pack.id) \(voice) open=\(open) firstAudio=\(stats.timeToFirstAudio)")
                }
            }
            XCTAssertNotNil(store.installed(pack))
            try store.remove(pack)
            XCTAssertNil(store.installed(pack))
        }
    }

    func testPublicDownload() async throws {
        guard let fixtures = ProcessInfo.processInfo.environment["PHONON_PACK_FIXTURES"] else {
            throw XCTSkip("Isolated network fixture root was not supplied")
        }
        let root = URL(fileURLWithPath: fixtures, isDirectory: true).appendingPathComponent("live-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let pack = try XCTUnwrap(LanguagePack.catalogue.first { $0.id == "nl" })
        let store = LanguagePackStore(root: root)
        try await store.download(pack, progress: { _ in }) { models in
            let engine = NativeEngine(models: models, language: "nl", checkpoint: true)
            let info = try await engine.ready()
            XCTAssertTrue(pack.accepts(languages: info.languages, voices: info.voices))
        }
        XCTAssertNotNil(store.installed(pack))
        try store.remove(pack)
    }
}
