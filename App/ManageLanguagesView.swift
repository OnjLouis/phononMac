import Foundation
import SpeechCore
import SwiftUI

@MainActor final class LanguageJobs: ObservableObject {
    @Published private(set) var running = false
    @Published private(set) var removing = false
    @Published private(set) var states: [String: String] = [:]
    @Published private(set) var installed: Set<String> = []
    @Published private(set) var incomplete: Set<String> = []
    @Published private(set) var completion: String?
    private var task: Task<Void, Never>?
    private var migration: Task<Void, Never>?

    init() { refresh() }

    func prepareExisting(preferred: String) {
        guard migration == nil, !running, !ProcessInfo.processInfo.isLowPowerModeEnabled else { return }
        let packs = LanguagePack.catalogue.filter { installed.contains($0.id) }
            .sorted { $0.locale == preferred && $1.locale != preferred }
        migration = Task(priority: .utility) { [weak self] in
            defer { self?.migration = nil }
            for pack in packs {
                guard !Task.isCancelled, !ProcessInfo.processInfo.isLowPowerModeEnabled,
                      ProcessInfo.processInfo.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue
                else { return }
                guard let model = OptionalLanguages.model(pack), model.checkpoint,
                      PackAcceleration.ready(in: model.url) == nil else { continue }
                self?.states[pack.id] = "Preparing voices"
                defer { self?.states.removeValue(forKey: pack.id) }
                do {
                    try await PackAcceleration.prepare(pack, in: model.url, sample: PreviewSample.sample(for: pack.locale))
                } catch is CancellationError { return }
                catch { continue }
            }
        }
    }

    func pausePreparation() { migration?.cancel() }

    func installedStatus(_ pack: LanguagePack) -> String {
        let last = PlaybackStatus(defaults: UserDefaults(suiteName: VoiceCatalog.group))
            .label(pack: pack.id, imported: false)
        if let last { return PhononText.format("Installed, last synthesis: %1$@", last) }
        guard let model = OptionalLanguages.model(pack) else { return "Unavailable" }
        return PackAcceleration.ready(in: model.url) == nil ? "Installed, CPU" : "Installed, Core ML ready"
    }

    func refresh() {
        installed = Set(LanguagePack.catalogue.filter { OptionalLanguages.model($0) != nil }.map(\.id))
        let store = try? OptionalLanguages.store()
        incomplete = Set(LanguagePack.catalogue.filter { store?.removalPending($0) == true }.map(\.id))
    }

    func start(_ packs: [LanguagePack], removing: Bool, changed: @escaping @MainActor () -> Void) {
        guard !running, !packs.isEmpty else { return }
        self.removing = removing
        running = true
        let previous = migration
        previous?.cancel()
        completion = nil
        states = Dictionary(uniqueKeysWithValues: packs.map { ($0.id, "Queued") })
        task = Task {
            await previous?.value
            defer { running = false; task = nil }
            for pack in packs {
                var downloaded = false
                do {
                    try Task.checkCancellation()
                    if removing {
                        states[pack.id] = "Removing"
                        try await Task.detached { try OptionalLanguages.remove(pack) }.value
                    } else {
                        states[pack.id] = "Downloading"
                        let store = try OptionalLanguages.store()
                        try await store.download(pack, progress: { percent in
                            Task { @MainActor [weak self] in
                                guard let self, !self.removing, self.running, self.states[pack.id] != nil else { return }
                                let label = PhononText.format("Downloading, %1$@ percent", String(percent))
                                if self.states[pack.id] != label { self.states[pack.id] = label }
                            }
                        }, validate: { [weak self] root in
                            await self?.setPreparing(pack)
                            try await Self.checkSpeech(pack, root: root)
                            try Task.checkCancellation()
                            do {
                                try await PackAcceleration.prepare(pack, in: root, sample: PreviewSample.sample(for: pack.locale))
                            } catch is CancellationError { throw CancellationError() }
                            catch { /* Keep the tested CPU copy on unsupported hardware. */ }
                        })
                        downloaded = true
                    }
                    states.removeValue(forKey: pack.id)
                } catch {
                    states[pack.id] = Task.isCancelled ? "Cancelled" : error.localizedDescription
                }
                refresh()
                changed()
                if downloaded {
                    let message = PhononText.format("%1$@ is ready.", PhononText.language(pack))
                    completion = message
                    AccessibilityNotification.Announcement(message).post()
                }
            }
        }
    }

    func cancel() { task?.cancel() }
    func cancelAndWait() async {
        guard let active = task else { return }
        active.cancel()
        await active.value
    }
    private func setPreparing(_ pack: LanguagePack) { states[pack.id] = "Preparing voices" }

    nonisolated static func checkSpeech(_ pack: LanguagePack, root: URL) async throws {
        let engine = NativeEngine(models: root, language: pack.id, checkpoint: true)
        let info = try await engine.ready()
        guard pack.accepts(languages: info.languages, voices: info.voices) else { throw LanguagePackError.contents }
        let audio = PackPCMProbe()
        _ = try await engine.speak(SpeechRequest(text: PreviewSample.sample(for: pack.locale)),
                                   voice: pack.voices[0], language: pack.id) { audio.append($0) }
        guard audio.audible else { throw LanguagePackError.speech }
    }
}

private final class PackPCMProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    private var nonSilent = false
    private var invalid = false
    func append(_ samples: [Float]) {
        lock.lock(); defer { lock.unlock() }
        count += samples.count
        invalid = invalid || samples.contains { !$0.isFinite }
        nonSilent = nonSilent || samples.contains { abs($0) > 0.001 }
    }
    var audible: Bool {
        lock.lock(); defer { lock.unlock() }
        return count >= 12_000 && nonSilent && !invalid
    }
}

struct ManageLanguagesView: View {
    @ObservedObject var jobs: LanguageJobs
    let update: @MainActor () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<String> = []
    @State private var installedOnOpen: Set<String> = []
    @State private var confirmRemoval = false

    private var packs: [LanguagePack] {
        LanguagePack.catalogue.sorted { first, second in
            let a = installedOnOpen.contains(first.id)
            let b = installedOnOpen.contains(second.id)
            if a != b { return a }
            return first.name.localizedStandardCompare(second.name) == .orderedAscending
        }
    }
    private var downloads: [LanguagePack] {
        packs.filter { selected.contains($0.id) && !jobs.installed.contains($0.id) && !jobs.incomplete.contains($0.id) }
    }
    private var removals: [LanguagePack] {
        packs.filter { selected.contains($0.id) && (jobs.installed.contains($0.id) || jobs.incomplete.contains($0.id)) }
    }
    var body: some View {
        #if os(iOS)
        NavigationStack { contents.navigationTitle("Manage Languages") }
        #else
        contents.padding(20).frame(minWidth: 440, minHeight: 420)
        #endif
    }
    private var contents: some View {
        Form {
            Section("Languages") {
                if let completion = jobs.completion { Text(completion) }
                Button(PhononText.localized(selected.count == packs.count ? "Clear selection" : "Select all")) {
                    selected = selected.count == packs.count ? [] : Set(packs.map(\.id))
                }
                ForEach(packs) { pack in
                    let status = jobs.states[pack.id] ?? (jobs.incomplete.contains(pack.id) ? "Removal incomplete" :
                        jobs.installed.contains(pack.id) ? jobs.installedStatus(pack) : "Available")
                    let size = ByteCountFormatter.string(fromByteCount: pack.size, countStyle: .file)
                    Toggle(isOn: Binding(get: { selected.contains(pack.id) }, set: { select($0, pack.id) })) {
                        VStack(alignment: .leading) {
                            Text(PhononText.language(pack))
                            Text("\(size), \(PhononText.localized(status))").font(.caption)
                        }
                    }
                    .accessibilityLabel("\(PhononText.language(pack)), \(size), \(PhononText.localized(status))")
                }
            }
            Section {
                Button("Download Selected") { jobs.start(downloads, removing: false, changed: update) }
                    .disabled(jobs.running || downloads.isEmpty)
                Button("Remove Selected") { confirmRemoval = true }
                    .disabled(jobs.running || removals.isEmpty)
                if jobs.running { Button(PhononText.localized(jobs.removing ? "Cancel removal" : "Cancel download")) { jobs.cancel() } }
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .onAppear {
            jobs.refresh()
            installedOnOpen = jobs.installed
        }
        .confirmationDialog("Remove selected languages?", isPresented: $confirmRemoval, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { jobs.start(removals, removing: true, changed: update) }
        }
    }

    private func select(_ enabled: Bool, _ id: String) {
        if enabled { selected.insert(id) } else { selected.remove(id) }
    }
}
