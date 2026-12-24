import CryptoKit
import Foundation
import ZIPFoundation

public struct LanguagePack: Identifiable, Hashable, Sendable {
    public let id: String
    public let locale: String
    public let digest: String
    public let size: Int64
    public let voices: [String]

    private init(_ id: String, _ locale: String, _ digest: String, _ size: Int64, _ voices: [String]) {
        self.id = id
        self.locale = locale
        self.digest = digest
        self.size = size
        self.voices = voices
    }

    public var name: String { Locale.current.localizedString(forLanguageCode: id == "no" ? "nb" : id) ?? locale }
    public var folder: String { "\(id)-raw-v1" }
    public var url: URL {
        URL(string: "https://github.com/OnjLouis/phononNVDA/releases/download/language-packs-v1/phonon-\(id).zip")!
    }
    public var files: Set<String> {
        Set(["config.json", "tokenizer.json", "model.safetensors", "default-voice.safetensors",
             "NOTICE.txt", "LICENSE-model.txt", "LICENSE-voices.txt"] + voices.map { "voices/\($0).safetensors" })
    }
    public func accepts(languages: [String], voices: [String]) -> Bool {
        languages == [id] && Set(voices).subtracting(["default"]) == Set(self.voices)
    }

    // Pins match the shared Windows and Android language pack release.
    public static let catalogue: [Self] = [
        .init("ar", "ar-SA", "ffa63f9eb6c6b9aeefd621bb8b0d2e3daa4c26d27fafeae54f62c798849a2ae2", 105007720, ["Asma","Zainab","Tala","Ammar","Bilal","Suhaib"]),
        .init("fi", "fi-FI", "4e3c27dc9849b5849af4609ab0e31bc3b389d064cfac6c34b45c866ccef754d2", 104755239, ["Emmi","Aino","Sami","Petri","Juha"]),
        .init("hi", "hi-IN", "28e2d464bd29b8da21355158048a3c16186f3f40de78b5a0cc1af94f71dcc76d", 105004256, ["Neha","Priya","Shreya","Siddharth","Aditya","Rahul"]),
        .init("it", "it-IT", "71f14e2eef76833c97525aa16ccf06afe7dd541e507aeb126d42768bbcd79336", 104829570, ["Corrado","Francesca","Giulia","Luca","Martina","Matteo"]),
        .init("ja", "ja-JP", "df8744099cdb01569e80cb9bf37afe557b934ca4ee10ca7f5d66e6443701f7d2", 104985227, ["Yui","Rina","Haruka","Kenji","Takumi","Haruto"]),
        .init("ko", "ko-KR", "11c3a4e13e67b3e6bb0a79849d54421eee3ebb4aa48295443b7663c34180dd0f", 104990532, ["Yerin","Mijin","Hyesun","Hyunwoo","Jinwoo","Kyungmin"]),
        .init("nl", "nl-NL", "bf954884f1149aa8a9834a888be7834e9a4a5f066b350fcedf7cf920abb46fe7", 104916131, ["Ingrid","Eva","Annemiek","Thijs","Rutger","Maarten"]),
        .init("no", "nb-NO", "f4c4f50003ce893b8a3e6bcb2d226d9e5424bbdbd063873927fd897c74288940", 104745431, ["Hanne","Marte","Eirik","Morten","Kjetil"]),
        .init("pl", "pl-PL", "6c9638c57c7ffd0a27f4bbf9b4882170c95eddab205ba038933aea9b5255ba83", 104999166, ["Karolina","Marta","Natalia","Pawe\u{0142}","\u{0141}ukasz","Micha\u{0142}"]),
        .init("sv", "sv-SE", "e8b6f8cc672672e957573a95bffe0a0cacf673aa83dbe083c8ed5da28fdf3cd7", 104998197, ["Mattias","Gustav","Fredrik","Lovisa","Maja","Saga"]),
    ]
}

public enum LanguagePackError: LocalizedError {
    case download, checksum, contents, speech, location
    public var errorDescription: String? {
        switch self {
        case .download: return "The language pack could not be downloaded."
        case .checksum: return "The download did not match the expected size and checksum."
        case .contents: return "The language pack contains unexpected files."
        case .speech: return "The language pack did not produce usable speech on this device."
        case .location: return "The language pack folder is unavailable."
        }
    }
}

public struct LanguagePackStore: Sendable {
    private let root: URL
    private static let limit: UInt64 = 160 * 1024 * 1024
    private static let marker = "Ready.json"
    public init(root: URL) { self.root = root }

    private func directory(_ pack: LanguagePack) -> URL { root.appendingPathComponent(pack.folder, isDirectory: true) }
    public func installed(_ pack: LanguagePack) -> URL? {
        let path = directory(pack)
        guard Self.regular(root, directory: true), Self.regular(path, directory: true),
              Self.regular(path.appendingPathComponent("voices"), directory: true) else { return nil }
        let marker = path.appendingPathComponent(Self.marker)
        guard Self.regular(marker, directory: false),
              let handle = try? FileHandle(forReadingFrom: marker) else { return nil }
        defer { try? handle.close() }
        let contents = try? handle.read(upToCount: 65)
        guard contents == Data(pack.digest.utf8) ||
            (pack.id == "it" && contents == Data(pack.folder.utf8)) else { return nil }
        return pack.files.allSatisfy { Self.regular(path.appendingPathComponent($0), directory: false) } ? path : nil
    }

    public func download(_ pack: LanguagePack, progress: @escaping @Sendable (Int) -> Void,
                         validate: @escaping @Sendable (URL) async throws -> Void) async throws {
        if installed(pack) != nil { return }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 20 * 60
        let watch = DownloadProgress(limit: pack.size, report: progress)
        let session = URLSession(configuration: config, delegate: watch, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let (file, reply) = try await session.download(from: pack.url)
        defer { try? FileManager.default.removeItem(at: file) }
        guard let response = reply as? HTTPURLResponse, response.statusCode == 200,
              response.url?.scheme == "https" else { throw LanguagePackError.download }
        try await install(pack, archive: file, validate: validate)
    }

    public func install(_ pack: LanguagePack, archive: URL,
                        validate: @escaping @Sendable (URL) async throws -> Void) async throws {
        if installed(pack) != nil { return }
        try Task.checkCancellation()
        try Self.verifyChecksum(archive, pack)
        let manager = FileManager.default
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        guard Self.regular(root, directory: true) else { throw LanguagePackError.location }
        var excluded = root
        var attributes = URLResourceValues()
        attributes.isExcludedFromBackup = true
        try excluded.setResourceValues(attributes)
        let target = directory(pack)
        guard !manager.fileExists(atPath: target.path) else { throw LanguagePackError.location }
        let stage = root.appendingPathComponent(".incoming-\(UUID())", isDirectory: true)
        #if os(iOS)
        try manager.createDirectory(at: stage, withIntermediateDirectories: false,
                                    attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        #else
        try manager.createDirectory(at: stage, withIntermediateDirectories: false)
        #endif
        defer { try? manager.removeItem(at: stage) }
        try Self.unpack(archive, pack, stage)
        try await validate(stage)
        try Task.checkCancellation()
        try Data(pack.digest.utf8).write(to: stage.appendingPathComponent(Self.marker), options: .atomic)
        try manager.moveItem(at: stage, to: target)
    }

    public func remove(_ pack: LanguagePack) throws {
        let manager = FileManager.default
        let retired = root.appendingPathComponent(".removing-\(pack.folder)", isDirectory: true)
        guard Self.regular(root, directory: true) else { throw LanguagePackError.location }
        if !manager.fileExists(atPath: retired.path) {
            guard let path = installed(pack) else { return }
            try Self.validateRemoval(path, pack)
            try manager.moveItem(at: path, to: retired)
        }
        try Self.validateRemoval(retired, pack)
        try manager.removeItem(at: retired)
    }

    public func removalPending(_ pack: LanguagePack) -> Bool {
        Self.regular(root.appendingPathComponent(".removing-\(pack.folder)"), directory: true)
    }

    private static func regular(_ url: URL, directory: Bool) -> Bool {
        guard let value = try? url.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey]),
              value.isSymbolicLink == false else { return false }
        return directory ? value.isDirectory == true : value.isRegularFile == true
    }

    private static func validateRemoval(_ root: URL, _ pack: LanguagePack) throws {
        guard regular(root, directory: true) else { throw LanguagePackError.location }
        let manager = FileManager.default
        for item in try manager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) {
            if item.lastPathComponent == PackAcceleration.folder {
                try PackAcceleration.validateRemoval(item, pack: pack)
            } else if item.lastPathComponent == "voices", regular(item, directory: true) {
                for voice in try manager.contentsOfDirectory(at: item, includingPropertiesForKeys: nil) {
                    guard pack.files.contains("voices/" + voice.lastPathComponent), regular(voice, directory: false)
                    else { throw LanguagePackError.contents }
                }
            } else {
                guard (item.lastPathComponent == marker || pack.files.contains(item.lastPathComponent)),
                      regular(item, directory: false) else { throw LanguagePackError.contents }
            }
        }
    }

    private static func verifyChecksum(_ file: URL, _ pack: LanguagePack) throws {
        guard let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize, Int64(size) == pack.size else {
            throw LanguagePackError.checksum
        }
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hash = SHA256()
        while let bytes = try handle.read(upToCount: 256 * 1024), !bytes.isEmpty {
            try Task.checkCancellation()
            hash.update(data: bytes)
        }
        guard hash.finalize().map({ String(format: "%02x", $0) }).joined() == pack.digest else {
            throw LanguagePackError.checksum
        }
    }

    private static func unpack(_ file: URL, _ pack: LanguagePack, _ stage: URL) throws {
        let archive = try Archive(url: file, accessMode: .read)
        var remaining = pack.files
        var bytes: UInt64 = 0
        for entry in archive {
            guard entry.type == .file, remaining.remove(entry.path) != nil, entry.uncompressedSize > 0,
                  entry.uncompressedSize <= limit - bytes else { throw LanguagePackError.contents }
            bytes += entry.uncompressedSize
        }
        guard remaining.isEmpty else { throw LanguagePackError.contents }
        let manager = FileManager.default
        try manager.createDirectory(at: stage.appendingPathComponent("voices"), withIntermediateDirectories: false)
        for entry in archive {
            try Task.checkCancellation()
            let output = stage.appendingPathComponent(entry.path)
            guard manager.createFile(atPath: output.path, contents: nil) else { throw LanguagePackError.location }
            let handle = try FileHandle(forWritingTo: output)
            defer { try? handle.close() }
            var written: UInt64 = 0
            _ = try archive.extract(entry) { data in
                try Task.checkCancellation()
                written += UInt64(data.count)
                guard written <= entry.uncompressedSize else { throw LanguagePackError.contents }
                try handle.write(contentsOf: data)
            }
            guard written == entry.uncompressedSize else { throw LanguagePackError.contents }
        }
    }
}

private final class DownloadProgress: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    let limit: Int64
    let report: @Sendable (Int) -> Void
    init(limit: Int64, report: @escaping @Sendable (Int) -> Void) {
        self.limit = limit
        self.report = report
    }
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {}
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        if totalBytesWritten > limit || (totalBytesExpectedToWrite > 0 && totalBytesExpectedToWrite != limit) {
            downloadTask.cancel()
            return
        }
        report(Int(min(99, totalBytesWritten * 100 / limit)))
    }
}
