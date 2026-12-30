import AVFoundation
import Foundation
import OSLog
import os
import SpeechCore

public final class PhononSpeechAudioUnit: AVSpeechSynthesisProviderAudioUnit {
    private let bus: AUAudioUnitBus
    private var buses: AUAudioUnitBusArray!
    private let state = NSLock()
    private var pipe = AudioPipe()
    private var task: Task<Void, Never>?
    private var models = [URL: NativeEngine]()
    private var sequence = 0
    private let logger = Logger(subsystem: "com.onj.phononmac", category: "provider")

    public override init(componentDescription: AudioComponentDescription,
                         options: AudioComponentInstantiationOptions = []) throws {
        bus = try AUAudioUnitBus(format: AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 1)!)
        try super.init(componentDescription: componentDescription, options: options)
        buses = AUAudioUnitBusArray(audioUnit: self, busType: .output, busses: [bus])
        pipe.finish()
        logger.debug("Provider initialized")
    }

    public override var outputBusses: AUAudioUnitBusArray { buses }
    public override var speechVoices: [AVSpeechSynthesisProviderVoice] {
        get {
            guard let models = try? VoiceCatalog.modelDirectory(),
                  FileManager.default.isReadableFile(atPath: models.appendingPathComponent("bundle.json").path) else { return [] }
            let voices = VoiceCatalog.availableVoices
            let fallback = VoiceCatalog.readingFallback(in: voices)
            return voices.map { $0.providerVoice(readingFallback: fallback) }
        }
        set {}
    }
    public override var internalRenderBlock: AUInternalRenderBlock {
        { flags, _, frameCount, _, list, _, _ in
            let buffers = UnsafeMutableAudioBufferListPointer(list)
            guard let target = buffers.first?.mData else { return kAudio_ParamError }
            self.state.lock(); let current = self.pipe; self.state.unlock()
            let result = current.read(into: target.assumingMemoryBound(to: Float.self), frames: Int(frameCount))
            if result.complete { flags.pointee.insert(.offlineUnitRenderAction_Complete) }
            return noErr
        }
    }

    private func model(for voice: VoiceDefinition) throws -> (url: URL, engine: NativeEngine) {
        let directory: URL
        let checkpoint: Bool
        if let pack = voice.pack {
            guard let location = OptionalLanguages.model(pack) else { throw RequestError.modelUnavailable }
            directory = location.url
            checkpoint = location.checkpoint
        } else {
            directory = try VoiceCatalog.modelDirectory()
            guard FileManager.default.isReadableFile(atPath: directory.appendingPathComponent("bundle.json").path) else {
                throw RequestError.modelUnavailable
            }
            checkpoint = false
        }
        let prepared = checkpoint && voice.importedStem == nil ? PackAcceleration.ready(in: directory) : nil
        let key = prepared ?? directory
        if let existing = models[key] { return (key, existing) }
        let created = NativeEngine(models: directory, language: voice.pack?.id ?? "en", checkpoint: checkpoint,
                                   allowAcceleration: voice.importedStem == nil)
        models[key] = created
        return (key, created)
    }

    private func importFile(for voice: VoiceDefinition) -> URL? {
        guard voice.pack != nil, let stem = voice.importedStem else { return nil }
        return try? VoiceCatalog.importStore().file(for: stem)
    }

    public override func synthesizeSpeechRequest(_ speech: AVSpeechSynthesisProviderRequest) {
        state.lock()
        sequence += 1
        let number = sequence
        logger.debug("Request \(number) received")
        let previous = task
        pipe.finish(discard: true)
        previous?.cancel()
        let current = AudioPipe()
        pipe = current
        do {
            guard let voice = VoiceCatalog.resolve(speech.voice.identifier) else { throw RequestError.modelUnavailable }
            let primary = try self.model(for: voice)
            let configured = VoiceCatalog.readingFallback(in: VoiceCatalog.availableVoices)
            let fallbackVoice = configured.flatMap {
                ReadingFallback.supports(primary: voice.language, fallback: $0.language) ? $0 : nil
            }
            let alternate = fallbackVoice.flatMap { try? self.model(for: $0) }
            models = models.filter { $0.key == primary.url || $0.key == alternate?.url }
            let externalVoice = importFile(for: voice)
            let fallbackFile = fallbackVoice.flatMap { importFile(for: $0) }
            let defaults = UserDefaults(suiteName: VoiceCatalog.group)
            let request = try SpeechRequest.parse(speech.ssmlRepresentation)
                .withPauseLength(.stored(in: VoiceCatalog.group))
                .withSystemPitchPreference(defaults)
                .withVolumeBoostPreference(defaults)
                .withGermanLabelBoundary(language: voice.language, allowsJetteCandidates: voice.importedStem == nil && voice.selection == "Jette")
            let logger = self.logger
            // Waiting for the cancelled predecessor keeps voice/language setters and
            // synthesis in one transaction; no stale task can change the new voice.
            task = Task {
                logger.debug("Request \(number) waiting for predecessor")
                await previous?.value
                logger.debug("Request \(number) predecessor finished")
                do {
                    try Task.checkCancellation()
                    let parts = request.parts
                    if !parts.isEmpty {
                        logger.debug("Request \(number) native start")
                        if request.needsPhraseRendering(readingFallback: alternate != nil) {
                            var canFallback = alternate != nil
                            for (index, part) in parts.enumerated() {
                                try Task.checkCancellation()
                                switch part {
                                case .silence(let ms):
                                    let frames = AudioPipe.sampleRate * ms / 1000
                                    guard current.push(Array(repeating: 0, count: frames)) else { throw CancellationError() }
                                case .speech(let text, let offset):
                                    let runs = request.readingRuns(text, sourceOffset: offset, primary: voice.language,
                                                                   fallback: canFallback ? (fallbackVoice?.language ?? "") : "")
                                    for (runIndex, run) in runs.enumerated() {
                                        let chunk = request.speechPart(run.text, sourceOffset: offset + run.offset)
                                        let delivered = OSAllocatedUnfairLock(initialState: false)
                                        func play(_ selected: VoiceDefinition, _ engine: NativeEngine, file: URL?) async throws {
                                            let trimmer = request.volume > 0
                                                ? SpeechJoinTrimmer(sampleRate: AudioPipe.sampleRate, volume: request.volume,
                                                    leading: index > 0 || runIndex > 0,
                                                    trailing: index + 1 < parts.count || runIndex + 1 < runs.count) : nil
                                            let stats = try await engine.speak(chunk, voice: selected.selection,
                                                      language: selected.language, voiceLocale: selected.locale,
                                                      externalVoice: file) { samples in
                                                let audio = trimmer?.process(samples) ?? samples
                                                if !audio.isEmpty && current.push(audio) { delivered.withLock { $0 = true } }
                                            }
                                            try Task.checkCancellation()
                                            if let trimmer, !current.push(trimmer.finish()) { throw CancellationError() }
                                            if stats.frames > 0, delivered.withLock({ $0 }) {
                                                PlaybackStatus(defaults: UserDefaults(suiteName: VoiceCatalog.group))
                                                    .record(stats.computeUnit, pack: selected.pack?.id, imported: selected.importedStem != nil)
                                            }
                                        }
                                        if canFallback, run.usesFallback, let fallbackVoice, let alternate {
                                            do {
                                                try await play(fallbackVoice, alternate.engine, file: fallbackFile)
                                                continue
                                            } catch {
                                                try Task.checkCancellation()
                                                canFallback = false
                                                if delivered.withLock({ $0 }) { continue }
                                            }
                                        }
                                        try await play(voice, primary.engine, file: externalVoice)
                                    }
                                }
                            }
                        } else {
                            let delivered = OSAllocatedUnfairLock(initialState: false)
                            let stats = try await primary.engine.speak(request, voice: voice.selection, language: voice.language,
                                                      voiceLocale: voice.locale, externalVoice: externalVoice) { samples in
                                if !samples.isEmpty && current.push(samples) { delivered.withLock { $0 = true } }
                            }
                            try Task.checkCancellation()
                            if stats.frames > 0, delivered.withLock({ $0 }) {
                                PlaybackStatus(defaults: UserDefaults(suiteName: VoiceCatalog.group))
                                    .record(stats.computeUnit, pack: voice.pack?.id, imported: voice.importedStem != nil)
                            }
                        }
                        logger.debug("Request \(number) native finished")
                    }
                } catch is CancellationError {
                    // Expected while navigating; the obsolete FIFO was already discarded.
                } catch {
                    logger.error("Speech generation failed: \(error.localizedDescription, privacy: .public)")
                }
                current.finish()
                logger.debug("Request \(number) task finished")
            }
        } catch {
            current.finish()
            logger.error("Speech request could not start: \(error.localizedDescription, privacy: .public)")
        }
        state.unlock()
    }

    public override func cancelSpeechRequest() {
        state.lock()
        logger.debug("Request \(self.sequence) cancelled")
        pipe.finish(discard: true)
        task?.cancel()
        state.unlock()
    }

    deinit { logger.debug("Provider released"); pipe.finish(discard: true); task?.cancel() }
}
