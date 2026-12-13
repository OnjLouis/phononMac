import Foundation
import PhononTTS

public enum DraftVoice {
    public static func render(_ data: Data, models: URL, text: String, language: String, checkpoint: Bool = false,
                              onAudio: @escaping @Sendable ([Float]) -> Void) async throws {
        try Task.checkCancellation()
        guard !data.isEmpty, data.count <= 4 * 1024 * 1024 else {
            throw PhononError(description: "The voice file size is not supported.")
        }
        let manager = FileManager.default
        let scratch = manager.temporaryDirectory.appendingPathComponent("phonon-preview-" + UUID().uuidString)
        try manager.createDirectory(at: scratch, withIntermediateDirectories: false,
                                    attributes: [.posixPermissions: 0o700])
        defer { try? manager.removeItem(at: scratch) }
        let voices = scratch.appendingPathComponent("voices")
        try manager.createDirectory(at: voices, withIntermediateDirectories: false)
        if checkpoint {
            let file = voices.appendingPathComponent("draft.safetensors")
            try write(data, to: file)
            let engine = try await checkpointVoice(file, models: models, language: language)
            try Task.checkCancellation()
            try await engine.speak(text, onAudio: onAudio)
            return
        }
        // Reuse installed weights, but expose only the draft in this engine's private catalogue.
        let modelFiles = try manager.contentsOfDirectory(at: models, includingPropertiesForKeys: nil)
        for file in modelFiles where file.pathExtension == "mlpackage" || file.pathExtension == "mlmodelc"
            || ["host.safetensors", "tokenizer.json", "bundle.json"].contains(file.lastPathComponent) {
            try manager.createSymbolicLink(at: scratch.appendingPathComponent(file.lastPathComponent),
                                           withDestinationURL: file)
        }
        let stem = "preview-" + UUID().uuidString.lowercased()
        let voiceFile = voices.appendingPathComponent(stem + ".safetensors")
        try write(data, to: voiceFile)
        let engine = try await Phonon.load(models: scratch, language: Language(rawValue: language) ?? .english)
        try Task.checkCancellation()
        try await engine.setVoice(stem)
        try Task.checkCancellation()
        try await engine.speak(text, onAudio: onAudio)
        try Task.checkCancellation()
    }

    public static func validateCheckpoint(_ data: Data, models: URL, language: String) async throws {
        guard !data.isEmpty, data.count <= 4 * 1024 * 1024 else {
            throw PhononError(description: "The voice file size is not supported.")
        }
        let manager = FileManager.default
        let scratch = manager.temporaryDirectory.appendingPathComponent("phonon-preview-" + UUID().uuidString)
        try manager.createDirectory(at: scratch, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? manager.removeItem(at: scratch) }
        let file = scratch.appendingPathComponent("draft.safetensors")
        try write(data, to: file)
        _ = try await checkpointVoice(file, models: models, language: language)
    }

    private static func checkpointVoice(_ file: URL, models: URL, language: String) async throws -> Phonon {
        let engine = try await Phonon.load(models: models, language: Language(rawValue: language) ?? .none, computeUnit: .cpu)
        try Task.checkCancellation()
        try await engine.addVoice("phonon-draft", file: file)
        try await engine.setVoice("phonon-draft")
        return engine
    }

    private static func write(_ data: Data, to file: URL) throws {
        #if os(iOS)
        try data.write(to: file, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: file, options: .atomic)
        #endif
    }
}
