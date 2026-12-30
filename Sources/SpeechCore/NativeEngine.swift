import Foundation
import PhononTTS

public actor NativeEngine {
    private let models: URL
    private var loading: RecoverableModel<Phonon>
    private var tail: Task<Void, Never>?
    private var registeredImports = Set<String>()

    public init(models: URL, language: String = "en", checkpoint: Bool = false, allowAcceleration: Bool = true) {
        self.models = models
        let locale = Language(rawValue: language) ?? .none
        let prepared = checkpoint && allowAcceleration ? PackAcceleration.ready(in: models) : nil
        loading = RecoverableModel(cpuOnly: checkpoint && prepared == nil) { cpu in
            try await Phonon.load(models: cpu ? models : (prepared ?? models), language: locale,
                                  computeUnit: cpu ? .cpu : .neuralEngine)
        }
    }

    public func ready() async throws -> (voices: [String], languages: [String]) {
        let engine = try await loading.value()
        return (engine.voices, engine.languages)
    }

    public func speak(_ request: SpeechRequest, voice: String, language: String,
                      voiceLocale: String? = nil,
                      externalVoice: URL? = nil,
                      onAudio: @escaping @Sendable ([Float]) -> Void) async throws -> SpeechStats {
        try Task.checkCancellation()
        let predecessor = tail
        // Actors are reentrant at await points. Serialize the whole operation,
        // not just each native setter, so concurrent requests cannot swap voices.
        let operation = Task {
            await predecessor?.value
            try Task.checkCancellation()
            var engine = try await self.loading.value()
            try Task.checkCancellation()
            var selectedVoice = VoiceResources.resolve(voice, available: engine.voices)
            if let externalVoice {
                if !self.registeredImports.contains(voice) {
                    try await engine.addVoice(voice, file: externalVoice)
                    self.registeredImports.insert(voice)
                }
                selectedVoice = voice
            } else if selectedVoice == nil && voice.hasPrefix("imported-"),
               FileManager.default.isReadableFile(atPath: self.models.appendingPathComponent("voices/" + voice + ".safetensors").path) {
                let models = self.models
                let reload = RecoverableModel { cpu in
                    try await Phonon.load(models: models, language: .english, computeUnit: cpu ? .cpu : .neuralEngine)
                }
                engine = try await reload.value()
                self.loading = reload
                selectedVoice = VoiceResources.resolve(voice, available: engine.voices)
            }
            try Task.checkCancellation()
            guard let selectedVoice = selectedVoice ?? (voice.hasPrefix("imported-")
                ? VoiceResources.resolve("Freya", available: engine.voices) : nil) else {
                throw PhononError(description: "The selected voice is not available in the prepared model.")
            }
            if engine.voice != selectedVoice { try await engine.setVoice(selectedVoice) }
            try Task.checkCancellation()
            let selected: Language = language == "en" && voiceLocale == "en-GB"
                ? .britishEnglish : (Language(rawValue: language) ?? .none)
            if engine.language != selected { try await engine.setLanguage(selected) }
            try Task.checkCancellation()
            let processor = try SpeechProcessor(rate: request.rate, pitch: request.pitch, volume: request.volume,
                                                volumeBoost: request.volumeBoost,
                                                pauseLength: request.pauseLength)
            // Only the resolved, bundled Jette voice receives the provisional
            // local pronunciation candidates. Do not apply a Jette-specific
            // prompt to other voices or user-imported voice embeddings.
            let isBundledJette = externalVoice == nil && VoiceResources.resolve("Jette", available: [selectedVoice]) != nil
            let text = request.synthesisText(language: language, voiceLocale: voiceLocale, allowsJetteCandidates: isBundledJette)
            let stats = try await engine.speak(text) { samples in
                onAudio(processor.process(samples))
            }
            try Task.checkCancellation()
            onAudio(processor.finish())
            return stats
        }
        tail = Task { _ = try? await operation.value }
        return try await withTaskCancellationHandler {
            try await operation.value
        } onCancel: {
            operation.cancel()
        }
    }
}
