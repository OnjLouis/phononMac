import Foundation
import PhononTTS

/// A single replaceable preference per model, shared with the speech extension.
/// No text, voice identifiers, timestamps or per-request history.
public struct PlaybackStatus {
    private let defaults: UserDefaults?
    public init(defaults: UserDefaults?) { self.defaults = defaults }

    private func key(pack: String?, imported: Bool) -> String {
        "lastComputeUnit.v1." + (pack ?? "builtIn") + (imported && pack != nil ? ".import" : "")
    }

    public func record(_ unit: ComputeUnit, pack: String?, imported: Bool) {
        let name = key(pack: pack, imported: imported)
        let value = unit == .neuralEngine ? "coreml" : "cpu"
        guard defaults?.string(forKey: name) != value else { return }
        defaults?.set(value, forKey: name)
    }

    public func label(pack: String?, imported: Bool) -> String? {
        switch defaults?.string(forKey: key(pack: pack, imported: imported)) {
        case "coreml": return "Core ML (CPU and Neural Engine)"
        case "cpu": return pack == nil ? "Core ML (CPU only)" : "CPU"
        default: return nil
        }
    }

    public func clear(pack: String) {
        for imported in [false, true] {
            defaults?.removeObject(forKey: key(pack: pack, imported: imported))
        }
    }
}
