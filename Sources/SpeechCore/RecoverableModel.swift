import Foundation
import OSLog

actor RecoverableModel<Value: Sendable> {
    private let load: @Sendable (Bool) async throws -> Value
    private let cpuOnly: Bool
    private var pending: Task<Value, Error>?
    private var generation = 0

    init(cpuOnly: Bool = false, load: @escaping @Sendable (Bool) async throws -> Value) {
        self.cpuOnly = cpuOnly
        self.load = load
    }

    func value() async throws -> Value {
        if pending == nil {
            generation += 1
            let load = self.load
            let cpuOnly = self.cpuOnly
            pending = Task {
                // A checkpoint has no accelerated path to fall back from.
                if cpuOnly { return try await load(true) }
                do {
                    return try await load(false)
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    Logger(subsystem: "com.onj.phononmac", category: "model")
                        .notice("Accelerated model load failed; trying CPU.")
                    return try await load(true)
                }
            }
        }
        let attempt = generation
        do {
            return try await pending!.value
        } catch {
            // An older waiter must not clear a newer in-flight retry.
            if generation == attempt { pending = nil }
            throw error
        }
    }
}
