import Foundation
import PhononTTS

/// The app prepares the graph once. The provider only reads a complete, tested
/// copy and can always return to the original checkpoint without a download.
public enum PackAcceleration {
    static let folder = "CoreML-v1"
    private static let marker = "Prepared"
    private static let version = Data("ptts-0.8.5-coreml-v1".utf8)
    private static let compiled = ["flow-c1200.mlmodelc", "mimi-c266.mlmodelc"]

    static func validateRemoval(_ root: URL, pack: LanguagePack) throws {
        let manager = FileManager.default
        let files: Set<String> = [marker, "bundle.json", "host.safetensors", "tokenizer.json"]
        let voices = Set((pack.voices + ["default"]).map { $0 + ".safetensors" })
        let keys: Set<URLResourceKey> = [.isSymbolicLinkKey, .isRegularFileKey, .isDirectoryKey]
        func check(_ item: URL, directory: Bool) throws {
            let info = try item.resourceValues(forKeys: keys)
            guard info.isSymbolicLink == false, directory ? info.isDirectory == true : info.isRegularFile == true
            else { throw LanguagePackError.contents }
        }
        try check(root, directory: true)
        for item in try manager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) {
            let name = item.lastPathComponent
            if name == "voices" {
                try check(item, directory: true)
                for voice in try manager.contentsOfDirectory(at: item, includingPropertiesForKeys: nil) {
                    guard voices.contains(voice.lastPathComponent) else { throw LanguagePackError.contents }
                    try check(voice, directory: false)
                }
            } else if compiled.contains(name) {
                try check(item, directory: true)
                guard let entries = manager.enumerator(at: item, includingPropertiesForKeys: Array(keys))
                else { throw LanguagePackError.contents }
                for case let entry as URL in entries {
                    let info = try entry.resourceValues(forKeys: keys)
                    guard info.isSymbolicLink == false, info.isRegularFile == true || info.isDirectory == true
                    else { throw LanguagePackError.contents }
                }
            } else {
                guard files.contains(name) else { throw LanguagePackError.contents }
                try check(item, directory: false)
            }
        }
    }

    public static func ready(in raw: URL) -> URL? {
        let root = raw.appendingPathComponent(folder, isDirectory: true)
        let stamp = root.appendingPathComponent(marker)
        guard let info = try? root.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
              info.isDirectory == true, info.isSymbolicLink == false,
              let stampInfo = try? stamp.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              stampInfo.isRegularFile == true, stampInfo.isSymbolicLink == false,
              let handle = try? FileHandle(forReadingFrom: stamp) else { return nil }
        defer { try? handle.close() }
        guard (try? handle.read(upToCount: version.count + 1)) == version,
              FileManager.default.isReadableFile(atPath: root.appendingPathComponent("bundle.json").path),
              compiled.allSatisfy({ FileManager.default.fileExists(atPath: root.appendingPathComponent($0).path) })
        else { return nil }
        return root
    }

    public static func prepare(_ pack: LanguagePack, in raw: URL, sample: String) async throws {
        if ready(in: raw) != nil { return }
        try Task.checkCancellation()
        let manager = FileManager.default
        let target = raw.appendingPathComponent(folder, isDirectory: true)
        let stage = raw.deletingLastPathComponent().appendingPathComponent(".preparing-\(pack.id)", isDirectory: true)
        if manager.fileExists(atPath: stage.path) {
            // Only the app runs preparation, one pack at a time. A stopped app may leave a partial graph.
            try validateInterruptedStage(stage)
            try manager.removeItem(at: stage)
        }
        try manager.createDirectory(at: stage, withIntermediateDirectories: false)
        defer { try? manager.removeItem(at: stage) }
        try await Phonon.exportCheckpoint(raw, to: stage)
        try Task.checkCancellation()
        let language = Language(rawValue: pack.id) ?? .none
        let model = try await Phonon.load(models: stage, language: language, computeUnit: .neuralEngine)
        guard pack.accepts(languages: model.languages, voices: model.voices) else { throw LanguagePackError.contents }
        try await model.setVoice(pack.voices[0])
        let pcm = try await model.synthesize(sample)
        guard pcm.count > 1000, pcm.allSatisfy(\.isFinite), pcm.contains(where: { abs($0) > 0.001 })
        else { throw LanguagePackError.speech }
        try Task.checkCancellation()
        // The runtime loads the compiled copies directly. Retaining both doubles storage.
        let entries = try manager.contentsOfDirectory(at: stage, includingPropertiesForKeys: nil)
        let packages = entries.filter { $0.pathExtension == "mlpackage" }
        guard Set(packages.map { $0.deletingPathExtension().lastPathComponent + ".mlmodelc" }) == Set(compiled)
        else { throw LanguagePackError.contents }
        for package in packages {
            let compiled = package.deletingPathExtension().appendingPathExtension("mlmodelc")
            guard manager.fileExists(atPath: compiled.path) else { throw LanguagePackError.contents }
            try manager.removeItem(at: package)
        }
        try version.write(to: stage.appendingPathComponent(marker), options: .atomic)
        try validateRemoval(stage, pack: pack)
        try Task.checkCancellation()
        try manager.moveItem(at: stage, to: target)
    }

    private static func validateInterruptedStage(_ stage: URL) throws {
        let info = try stage.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard info.isDirectory == true, info.isSymbolicLink == false else { throw LanguagePackError.location }
        let allowed = Set([marker, "bundle.json", "host.safetensors", "tokenizer.json", "voices"]
            + compiled + compiled.map { $0.replacingOccurrences(of: ".mlmodelc", with: ".mlpackage") })
        let entries = try FileManager.default.contentsOfDirectory(at: stage, includingPropertiesForKeys: nil)
        guard entries.allSatisfy({ allowed.contains($0.lastPathComponent) }) else { throw LanguagePackError.contents }
    }
}
