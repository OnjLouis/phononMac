import AppKit
import SwiftUI
import SpeechCore
import UniformTypeIdentifiers

struct OpenedMacVoice: Identifiable {
    let id = UUID()
    let name: String
    let result: Result<Data, Error>

    init(url: URL) {
        name = String(url.deletingPathExtension().lastPathComponent.prefix(80))
        result = Result { try MacVoiceStore.snapshotSelectedFile(url) }
    }
}

struct MacImportView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var entries = [MacVoiceStore.Entry]()
    @State private var selected: UUID?
    @State private var picking = false
    @State private var editing = false
    @State private var saving = false
    @State private var confirmingRemoval = false
    @State private var source: Data?
    @State private var existing: MacVoiceStore.Entry?
    @State private var name = ""
    @State private var locale = ""
    @State private var error: String?
    @StateObject private var preview = ImportedVoicePreview()
    @Binding var incoming: OpenedMacVoice?
    let onChange: () -> Void

    var body: some View {
        VStack(alignment: .leading) {
            List(selection: $selected) {
                ForEach(entries, id: \.key) { entry in
                    Text("\(entry.name), \(languageName(entry.locale))").tag(entry.key)
                }
            }.accessibilityLabel("Imported voices")
                .help("Select a voice to change its language or remove it.")
            PreviewActionLayout {
                Button("Add Voice", systemImage: "plus", action: pickVoice).disabled(picking)
                    .help("Choose a compatible Phonon voice file in safetensors format.")
                Button("Change Language") { changeLanguage() }.disabled(selected == nil)
                    .help("Moves the selected voice to another language without reimporting it.")
                Button("Remove Voice", systemImage: "minus", role: .destructive) { confirmingRemoval = true }
                    .disabled(selected == nil)
                    .help("Asks before removing the voice from Phonon and VoiceOver.")
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding().frame(minWidth: 560, minHeight: 240)
        .onAppear(perform: load)
        .onChange(of: incoming?.id, initial: true) { _, _ in openIncoming() }
        .onChange(of: picking) { _, _ in openIncoming() }
        .onChange(of: error) { _, _ in openIncoming() }
        .onChange(of: confirmingRemoval) { _, _ in openIncoming() }
        .sheet(isPresented: $editing, onDismiss: {
            preview.stop()
            source = nil
            existing = nil
            openIncoming()
        }) {
            Form {
                if existing == nil {
                    TextField("Voice name", text: $name)
                        .help("This name appears in Phonon and in the VoiceOver voice list.")
                }
                Picker("Spoken language", selection: $locale) {
                    Text("Choose a language").tag("")
                    ForEach(MacVoiceStore.availableLocales, id: \.self) { Text(languageName($0)).tag($0) }
                }
                .help("Sets which language lists this voice appears in.")
                HStack {
                    Button("Preview Voice") { playPreview() }.disabled(preview.playing)
                        .help("Reads a sample before you save. It uses English if no language is set.")
                    Button("Stop Preview") { preview.stop() }.disabled(!preview.playing)
                }
                if !preview.message.isEmpty { Text(PhononText.localized(preview.message)) }
                HStack {
                    Button("Cancel", role: .cancel) { editing = false }.keyboardShortcut(.cancelAction).disabled(saving)
                    Button(PhononText.localized(existing == nil ? "Import" : "Save")) { save() }
                        .keyboardShortcut(.defaultAction).disabled(locale.isEmpty || saving)
                        .help(PhononText.localized(existing == nil ? "Adds this voice to Phonon and VoiceOver."
                                              : "Saves the new language for this voice."))
                }
            }.padding().frame(minWidth: 360).interactiveDismissDisabled(saving).onDisappear { preview.stop() }
        }
        .confirmationDialog("Remove this imported voice?", isPresented: $confirmingRemoval) {
            Button("Remove Voice", role: .destructive) { remove() }
        }
        .alert("Phonon voices", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: { Text(PhononText.localized(error ?? "")) }
    }

    private func pickVoice() {
        let panel = NSOpenPanel()
        panel.title = PhononText.localized("Choose a Phonon voice")
        panel.allowedContentTypes = [UTType(filenameExtension: "safetensors") ?? .data]
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        picking = true
        panel.begin { response in
            let selected = response == .OK
            let url = panel.url
            Task { @MainActor in
                defer { picking = false }
                guard selected else { return }
                guard let url else {
                    error = MacVoiceStore.Failure.unavailable.localizedDescription
                    return
                }
                let draft = await Task.detached(priority: .userInitiated) { OpenedMacVoice(url: url) }.value
                openDraft(draft)
            }
        }
    }

    private func openIncoming() {
        guard !picking, !editing, !confirmingRemoval, error == nil, source == nil, let incoming else { return }
        self.incoming = nil
        openDraft(incoming)
    }

    private func openDraft(_ draft: OpenedMacVoice) {
        switch draft.result {
        case .success(let bytes):
            source = bytes
            name = draft.name
            existing = nil
            locale = ""
            editing = true
        case .failure(let failure):
            error = failure.localizedDescription
        }
    }

    private func languageName(_ code: String) -> String {
        let name = PhononText.voiceLanguage(code)
        return OptionalLanguages.importAvailable(code) ? name : PhononText.format("%1$@, language pack not installed", name)
    }

    private func load() {
        entries = (try? VoiceCatalog.importStore().entries()) ?? []
        if !entries.contains(where: { $0.key == selected }) { selected = entries.first?.key }
    }

    private func changeLanguage() {
        guard let entry = entries.first(where: { $0.key == selected }) else { return }
        do {
            source = try VoiceCatalog.importStore().data(for: entry)
            existing = entry
            locale = OptionalLanguages.importAvailable(entry.locale) ? entry.locale : ""
            editing = true
        } catch { self.error = error.localizedDescription }
    }

    private func playPreview() {
        guard let source else { return }
        do {
            let data = OptionalLanguages.pack(locale: locale) == nil
                ? try MacVoiceStore.project(source, projection: AppModel.projection) : source
            preview.play(data, locale: locale.isEmpty ? "en-US" : locale)
        } catch { self.error = error.localizedDescription }
    }

    private func save() {
        guard let source, !saving else { return }
        let selectedLocale = locale, selectedName = name, existing = self.existing
        saving = true
        preview.stop()
        Task {
            defer { saving = false }
            do {
                if let pack = OptionalLanguages.pack(locale: selectedLocale) {
                    guard let model = OptionalLanguages.model(pack), model.checkpoint else { throw MacVoiceStore.Failure.packRequired }
                    try await DraftVoice.validateCheckpoint(source, models: model.url, language: pack.id)
                }
                let store = try VoiceCatalog.importStore()
                let key: UUID
                if let existing {
                    try store.changeLanguage(existing, to: selectedLocale, projection: AppModel.projection)
                    key = existing.key
                } else {
                    key = try store.add(source, name: selectedName, locale: selectedLocale, projection: AppModel.projection).key
                }
                editing = false
                load()
                selected = key
                onChange()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func remove() {
        guard let entry = entries.first(where: { $0.key == selected }) else { return }
        do { try VoiceCatalog.importStore().remove(entry) }
        catch { self.error = error.localizedDescription }
        load()
        onChange()
    }
}
