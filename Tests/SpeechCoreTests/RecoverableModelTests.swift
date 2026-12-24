import XCTest
@testable import SpeechCore

final class RecoverableModelTests: XCTestCase {
    private enum Failure: Error { case load }

    private actor Loader {
        private(set) var calls: [Bool] = []
        let failures: Int

        init(failures: Int) { self.failures = failures }

        func load(cpu: Bool) async throws -> Int {
            calls.append(cpu)
            if calls.count <= failures { throw Failure.load }
            return cpu ? 2 : 1
        }
    }

    func testSuccessfulFastLoadIsSharedAndDoesNotUseCPU() async throws {
        let loader = Loader(failures: 0)
        let model = RecoverableModel { try await loader.load(cpu: $0) }
        async let first = model.value()
        async let second = model.value()
        let values = try await [first, second]
        let calls = await loader.calls
        XCTAssertEqual(values, [1, 1])
        XCTAssertEqual(calls, [false])
    }

    func testCheckpointDoesNotRetryTheSameCPUPath() async throws {
        let loader = Loader(failures: 1)
        let model = RecoverableModel(cpuOnly: true) { try await loader.load(cpu: $0) }
        do {
            _ = try await model.value()
            XCTFail("A failed checkpoint load must not repeat the same work")
        } catch Failure.load {}
        let first = await loader.calls
        XCTAssertEqual(first, [true])
        let retry = try await model.value()
        XCTAssertEqual(retry, 2)
        let calls = await loader.calls
        XCTAssertEqual(calls, [true, true])
    }

    func testCPUIsCachedOnlyAfterAcceleratedLoadFails() async throws {
        let loader = Loader(failures: 1)
        let model = RecoverableModel { try await loader.load(cpu: $0) }
        let first = try await model.value()
        let second = try await model.value()
        let calls = await loader.calls
        XCTAssertEqual([first, second], [2, 2])
        XCTAssertEqual(calls, [false, true])
    }

    func testFailedLoadCanRecoverOnNextRequest() async throws {
        let loader = Loader(failures: 2)
        let model = RecoverableModel { try await loader.load(cpu: $0) }
        do {
            _ = try await model.value()
            XCTFail("Expected both model loads to fail")
        } catch Failure.load {}
        let second = try await model.value()
        let calls = await loader.calls
        XCTAssertEqual(second, 1)
        XCTAssertEqual(calls, [false, true, false])
    }
}
