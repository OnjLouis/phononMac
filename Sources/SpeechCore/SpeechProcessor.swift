import Foundation
import SonicDSP

/// Per-utterance streaming DSP; never shared between requests or called by the render block.
public final class SpeechProcessor: @unchecked Sendable {
    private let stream: sonicStream
    private let muted: Bool
    private let volumeBoost: Bool
    private var pauses: PauseFilter
    public init(rate: Float, pitch: Float, volume: Float, volumeBoost: Bool = false,
                pauseLength: PauseLength = .unchanged) throws {
        guard let stream = sonicCreateStream(24_000, 1) else { throw RequestError.modelUnavailable }
        self.stream = stream
        muted = volume == 0
        self.volumeBoost = volumeBoost && !muted
        pauses = PauseFilter(mode: pauseLength, volume: max(0, min(1, volume)))
        sonicSetSpeed(stream, max(0.5, min(3, rate)))
        sonicSetPitch(stream, max(0.5, min(2, pitch)))
        sonicSetVolume(stream, max(0, min(1, volume)))
    }
    deinit { sonicDestroyStream(stream) }

    public func process(_ samples: [Float]) -> [Float] {
        samples.withUnsafeBufferPointer { _ = sonicWriteFloatToStream(stream, $0.baseAddress, Int32($0.count)) }
        return applyVolumeBoost(pauses.process(drain()))
    }
    public func finish() -> [Float] {
        sonicFlushStream(stream)
        return applyVolumeBoost(pauses.process(drain()) + pauses.finish())
    }
    private func applyVolumeBoost(_ samples: [Float]) -> [Float] {
        guard volumeBoost else { return samples }
        return samples.map(Self.boostedSample)
    }
    static func boostedSample(_ sample: Float) -> Float {
        guard sample.isFinite else { return 0 }
        let gain: Float = 1.5
        let knee: Float = 0.6
        let ceiling: Float = 0.8912509 // -1 dBFS
        let span = ceiling - knee
        let peak = min(abs(sample), 1) * gain
        let extra = max(0, peak - knee)
        let limited = extra > 0 ? knee + extra * span / (extra + span) : peak
        return sample.sign == .minus ? -limited : limited
    }
    private func drain() -> [Float] {
        let count = Int(sonicSamplesAvailable(stream))
        guard count > 0 else { return [] }
        var output = [Float](repeating: 0, count: count)
        let copied = output.withUnsafeMutableBufferPointer {
            sonicReadFloatFromStream(stream, $0.baseAddress, Int32($0.count))
        }
        return muted ? Array(repeating: 0, count: Int(copied)) : Array(output.prefix(Int(copied)))
    }
}
