import Foundation
import SpeechCore

enum OptionalLanguages {
    static var voices: [VoiceDefinition] {
        LanguagePack.catalogue.flatMap { p in p.voices.map { VoiceDefinition(name: $0, locale: p.locale) } }
    }
    static var installedVoices: [VoiceDefinition] {
        LanguagePack.catalogue.filter { model($0) != nil }.flatMap { p in
            p.voices.map { VoiceDefinition(name: $0, locale: p.locale) }
        }
    }
    static func installedSummary(_ voices: [VoiceDefinition]) -> String {
        let locales = Set(voices.map(\.locale))
        let names = LanguagePack.catalogue.filter { locales.contains($0.locale) }.map(\.name)
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        return names.isEmpty ? "" : " Downloaded languages: \(names.joined(separator: ", "))."
    }
    static func pack(name: String, locale: String) -> LanguagePack? {
        LanguagePack.catalogue.first { $0.locale == locale && $0.voices.contains(name) }
    }
    static func pack(locale: String) -> LanguagePack? {
        LanguagePack.catalogue.first { $0.locale == locale }
    }
    static func importAvailable(_ locale: String) -> Bool {
        guard let pack = pack(locale: locale) else { return true }
        return model(pack)?.checkpoint == true
    }
    static func root() throws -> URL {
        try VoiceCatalog.modelDirectory().deletingLastPathComponent().appendingPathComponent("Language Packs", isDirectory: true)
    }
    static func store() throws -> LanguagePackStore { try LanguagePackStore(root: root()) }
    static func model(_ pack: LanguagePack) -> (url: URL, checkpoint: Bool)? {
        if let dir = (try? store())?.installed(pack) { return (dir, true) }
        #if os(iOS)
        if pack.id == "it", let dir = try? legacyItalian(),
           let handle = try? FileHandle(forReadingFrom: dir.appendingPathComponent("Ready.json")) {
            defer { try? handle.close() }
            if (try? handle.read(upToCount: 64)) == Data("it-coreml-085".utf8) { return (dir, false) }
        }
        #endif
        return nil
    }
    static func remove(_ pack: LanguagePack) throws {
        try store().remove(pack)
        PlaybackStatus(defaults: UserDefaults(suiteName: VoiceCatalog.group)).clear(pack: pack.id)
        #if os(iOS)
        if pack.id == "it", let old = model(pack), !old.checkpoint {
            try FileManager.default.removeItem(at: old.url)
        }
        #endif
    }
    #if os(iOS)
    private static func legacyItalian() throws -> URL {
        let path = try root().appendingPathComponent("it-coreml-085", isDirectory: true)
        let info = try path.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard info.isDirectory == true, info.isSymbolicLink == false else { throw LanguagePackError.location }
        return path
    }
    #endif
}
