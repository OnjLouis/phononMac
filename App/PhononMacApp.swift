import AppKit
import AVFoundation
import SwiftUI
import SpeechCore
import PhononTTS
import OSLog

@MainActor final class AppModel: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published var status = "Preparing voices..."
    @Published var ready = false
    @Published var speaking = false
    @Published private var imported = [VoiceDefinition]()
    @Published private var downloaded = OptionalLanguages.installedVoices
    let languageJobs = LanguageJobs()
    @Published private(set) var locale = "en-GB"
    @Published private(set) var selectedName = "Freya"
    @Published private var preview = PreviewSample()
    @Published private(set) var previewFieldID = 0
    var text: String { preview.text }
    var previewRevision: Int { preview.revision }
    private let synthesizer = AVSpeechSynthesizer()
    private var activeUtterance: AVSpeechUtterance?
    private let logger = Logger(subsystem: "com.onj.phononmac", category: "app")
    private var catalogue: [VoiceDefinition] { VoiceCatalog.all + downloaded + imported }
    var locales: [String] { Set(catalogue.map(\.locale)).sorted() }
    var voices: [VoiceDefinition] { catalogue.filter { $0.locale == locale } }
    var statusText: String {
        let state = PhononText.localized(status)
        guard ready else { return state }
        let selection = voices.first { $0.selection == selectedName }
        let last = PlaybackStatus(defaults: UserDefaults(suiteName: VoiceCatalog.group))
            .label(pack: selection?.pack?.id, imported: selection?.importedStem != nil)
        return state + " " + PhononText.summary(imported: imported.count)
            + PhononText.installedSummary(downloaded)
            + (last.map { " " + PhononText.format("Last synthesis for this model: %1$@.", $0) } ?? "")
    }

    override init() {
        super.init()
        synthesizer.delegate = self
        let defaults = UserDefaults.standard
        let savedLocale = defaults.string(forKey: "previewLocale")
        if savedLocale != nil {
            imported = VoiceCatalog.imported()
            if let savedLocale, locales.contains(savedLocale) { locale = savedLocale }
        }
        selectedName = defaults.string(forKey: "previewVoice") ?? selectedName
        changeLanguage()
        Task { await prepare() }
    }
    static var projection: URL? { Bundle.main.url(forResource: "Projection", withExtension: "bin") }
    func refreshImports() {
        imported = VoiceCatalog.imported()
        if let edited = imported.first(where: { $0.selection == selectedName }), locale != edited.locale {
            locale = edited.locale
            if !preview.isCustom { previewFieldID += 1 }
        }
        changeLanguage()
        saveSelection()
        AVSpeechSynthesisProviderVoice.updateSpeechVoices()
    }
    func refreshLanguages() {
        let active = voices.first { $0.selection == selectedName }
        downloaded = OptionalLanguages.installedVoices
        imported = VoiceCatalog.imported()
        if let active, active.pack != nil, !voices.contains(where: { $0.selection == active.selection }) {
            stop()
        }
        if !locales.contains(locale) {
            locale = "en-GB"
            selectedName = "Freya"
            if !preview.isCustom { previewFieldID += 1 }
        }
        changeLanguage()
        saveSelection()
        AVSpeechSynthesisProviderVoice.updateSpeechVoices()
    }
    func selectLanguage(_ next: String) {
        guard next != locale else { return }
        if !preview.isCustom { previewFieldID += 1 }
        locale = next
        changeLanguage()
        saveSelection()
    }
    func selectVoice(_ voice: String) {
        guard voice != selectedName, voices.contains(where: { $0.selection == voice }) else { return }
        selectedName = voice
        saveSelection()
    }
    private func saveSelection() {
        UserDefaults.standard.set(locale, forKey: "previewLocale")
        UserDefaults.standard.set(selectedName, forKey: "previewVoice")
    }
    private func changeLanguage() {
        if !voices.contains(where: { $0.selection == selectedName }) { selectedName = voices.first?.selection ?? "" }
        preview.follow(locale)
    }
    func editPreview(_ text: String, revision: Int) { preview.edit(text, revision: revision) }
    func resetPreview() {
        stop()
        preview.reset(locale)
    }
    func refresh() {
        AVSpeechSynthesisProviderVoice.updateSpeechVoices()
        status = "Voice list refreshed."
    }
    func prepare() async {
        do {
            guard let source = Bundle.main.url(forResource: "Models", withExtension: nil) else {
                throw RequestError.modelUnavailable
            }
            let models = try PhononModels.install(bundled: source, to: VoiceCatalog.modelDirectory())
            let engine = NativeEngine(models: models)
            let info = try await engine.ready()
            guard VoiceCatalog.all.allSatisfy({ VoiceResources.resolve($0.name, available: info.voices) != nil }),
                  info.languages.count == 5 else {
                throw RequestError.modelUnavailable
            }
            do { try VoiceCatalog.importStore().restoreRuntimeVoices() }
            catch { logger.error("Could not restore an imported voice: \(error.localizedDescription, privacy: .public)") }
            ready = true
            imported = VoiceCatalog.imported()
            AVSpeechSynthesisProviderVoice.updateSpeechVoices()
            status = "Ready."
            languageJobs.prepareExisting(preferred: locale)
            logger.info("Model preparation complete; \(VoiceCatalog.all.count, privacy: .public) voices are ready")
        } catch {
            status = PhononText.format("Voices could not be prepared: %1$@", error.localizedDescription)
            logger.error("Model preparation failed: \(error.localizedDescription, privacy: .public)")
        }
    }
    func test() {
        stop()
        guard let definition = voices.first(where: { $0.selection == selectedName }),
              let voice = AVSpeechSynthesisVoice.speechVoices().first(where: {
                  $0.identifier == definition.id || $0.identifier.hasSuffix(definition.id)
              }) else {
            status = "The system has not registered this voice yet. Refresh voices and try again."
            return
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        activeUtterance = utterance
        speaking = true; status = PhononText.format("Speaking with %1$@.", definition.name)
        synthesizer.speak(utterance)
    }
    func stop() {
        activeUtterance = nil
        synthesizer.stopSpeaking(at: .immediate)
        speaking = false
    }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            guard self.activeUtterance === utterance else { return }
            self.activeUtterance = nil
            self.speaking = false; self.status = "Ready."
        }
    }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            guard self.activeUtterance === utterance else { return }
            self.activeUtterance = nil; self.speaking = false
        }
    }
}

@MainActor private final class QuitWhileDownloading: NSObject, NSApplicationDelegate {
    weak var jobs: LanguageJobs?
    private var waiting = false

    func applicationShouldTerminate(_ app: NSApplication) -> NSApplication.TerminateReply {
        if waiting { return .terminateLater }
        guard let jobs else { return .terminateNow }
        if !jobs.running {
            jobs.pausePreparation()
            return .terminateNow
        }
        let alert = NSAlert()
        alert.messageText = PhononText.localized(jobs.removing ? "Language removal is in progress." : "Language downloads are still running.")
        alert.informativeText = PhononText.localized("Keep Phonon open to finish, or cancel and quit. Finished languages will stay installed.")
        alert.addButton(withTitle: PhononText.localized("Keep Phonon Open"))
        alert.addButton(withTitle: PhononText.localized("Cancel and Quit"))
        guard alert.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
        waiting = true
        Task {
            await jobs.cancelAndWait()
            waiting = false
            app.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}

@main struct PhononMacApp: App {
    @NSApplicationDelegateAdaptor(QuitWhileDownloading.self) private var appDelegate
    @StateObject private var model = AppModel()
    @StateObject private var updater = UpdateService()
    @AppStorage(PhononText.preference) private var interfaceLanguage = ""
    @State private var showingHelp = false
    @State private var managing = false
    @State private var managingLanguages = false
    @State private var choosingReadingFallback = false
    @State private var incomingVoice: OpenedMacVoice?
    @State private var incomingTicket: UUID?
    @AppStorage("pauseLength", store: UserDefaults(suiteName: VoiceCatalog.group))
    private var pauseLength = PauseLength.unchanged
    @AppStorage(SpeechRequest.ignoreSystemPitchKey, store: UserDefaults(suiteName: VoiceCatalog.group))
    private var ignoreSystemPitch = false
    @AppStorage(SpeechRequest.volumeBoostKey, store: UserDefaults(suiteName: VoiceCatalog.group))
    private var volumeBoost = false
    @AppStorage("updateFrequency") private var updateFrequency = "daily"
    @AppStorage("playOnVoiceChange") private var playOnVoiceChange = false
    var body: some Scene {
        WindowGroup("Phonon for Mac") {
            ScrollView(.vertical) { settingsForm }
                .environment(\.locale, Locale(identifier: PhononText.resolved(interfaceLanguage)))
                .environment(\.layoutDirection, PhononText.resolved(interfaceLanguage) == "ar" ? .rightToLeft : .leftToRight)
                .frame(minWidth: 540, minHeight: 340)
                .onOpenURL(perform: openVoiceFile)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    model.objectWillChange.send()
                }
                .task {
                    appDelegate.jobs = model.languageJobs
                    updater.start()
                }
        }
        .defaultSize(width: 720, height: 680)
        .windowResizability(.contentMinSize)
    }

    private var settingsForm: some View {
        Group {
            // A column form can force a wide ideal size when a picker or status grows.
            VStack(alignment: .leading, spacing: 10) {
                Text("Phonon for Mac \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")").font(.headline)
                Picker("App language", selection: $interfaceLanguage) {
                    Text("System default").tag("")
                    ForEach(PhononText.languages, id: \.self) { code in
                        Text(PhononText.name(code)).tag(code)
                    }
                }
                .help("Changes menus and Help, not the speaking voice.")
                SteppedPicker(title: "language", choices: model.locales, selection: model.locale, id: \.self,
                              name: languageName, select: model.selectLanguage) {
                    Picker("Language", selection: Binding(get: { model.locale }, set: model.selectLanguage)) {
                        ForEach(model.locales, id: \.self) { locale in Text(languageName(locale)).tag(locale) }
                    }
                    .help("Filters the preview voices and sets the language of the sample.")
                }
                SteppedPicker(title: "voice", choices: model.voices, selection: model.selectedName, id: \.selection,
                              name: { $0.name }, select: { model.selectVoice($0.selection) }) {
                    Picker("Voice", selection: Binding(get: { model.selectedName }, set: model.selectVoice)) {
                        ForEach(model.voices) { voice in Text(voice.name).tag(voice.selection) }
                    }
                    .help("Changes the preview voice, not your VoiceOver voice.")
                }
                .onChange(of: model.selectedName) { _, _ in
                    if playOnVoiceChange && model.ready && !model.text.isEmpty { model.test() }
                }
                Toggle("Play when voice changes", isOn: $playOnVoiceChange)
                    .help("Reads the current test text when you select a voice.")
                Picker("Pause length", selection: $pauseLength) {
                    ForEach(PauseLength.allCases) { Text(PhononText.localized($0.label)).tag($0) }
                }
                .help("Adjusts gaps in Phonon speech, including in VoiceOver.")
                Toggle("Ignore system pitch changes", isOn: $ignoreSystemPitch)
                    .help("Keeps the voice's natural pitch without changing rate or volume.")
                Toggle("Volume boost", isOn: $volumeBoost)
                    .help("Makes Phonon speech louder in the preview and VoiceOver without overriding mute.")
                Button("Phonon Language Fallback") { choosingReadingFallback = true }
                    .disabled(!model.ready)
                    .help("Chooses a voice for mixed-language reading when Phonon receives both languages.")
                    .sheet(isPresented: $choosingReadingFallback) {
                        MacReadingFallbackPicker(voices: VoiceCatalog.availableVoices)
                    }
                previewField
                PreviewActionLayout() {
                    Button("Test Voice") { model.test() }.disabled(!model.ready || model.text.isEmpty)
                        .keyboardShortcut("t", modifiers: .command)
                        .help("Reads the test text with the selected preview voice.")
                    Button("Stop") {
                        if model.speaking { model.stop() }
                    }
                        .disabled(!model.ready)
                        .help("Stops the preview without interrupting VoiceOver.")
                    Button("Reset Sample") { model.resetPreview() }
                        .keyboardShortcut("r", modifiers: .command)
                        .help("Replaces your test text with the sample for the selected language.")
                    Button("Refresh Voices") { model.refresh() }.disabled(!model.ready)
                        .help("Refreshes the voice list available to Phonon and VoiceOver.")
                    Button("Help") { showingHelp = true }
                        .keyboardShortcut("?", modifiers: .command)
                        .help("Opens the guide to using Phonon with VoiceOver.")
                        .sheet(isPresented: $showingHelp) { MacHelpView() }
                }
                Text(model.statusText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .focusable()
                    .accessibilityLabel(PhononText.format("Status: %1$@", model.statusText))
                Button("Manage Languages") { model.stop(); managingLanguages = true }.disabled(!model.ready)
                    .help("Installs or removes optional languages.")
                    .sheet(isPresented: $managingLanguages, onDismiss: presentIncomingVoice) { ManageLanguagesView(jobs: model.languageJobs, update: model.refreshLanguages) }
                Button("Manage Imported Voices") { managing = true }.disabled(!model.ready)
                    .help("Opens the list for adding, editing, or removing imported voices.")
                    .sheet(isPresented: $managing) { MacImportView(incoming: $incomingVoice, onChange: model.refreshImports) }
                Divider()
                Picker("Check for updates", selection: $updateFrequency) {
                    ForEach(UpdateFrequency.allCases) { value in Text(PhononText.localized(value.title)).tag(value.rawValue) }
                }
                .help("Sets how often Phonon automatically checks for updates.")
                Button("Check Now") { updater.check() }.disabled(updater.busy)
                    .help("Checks immediately and asks before installing an update.")
                if !updater.status.isEmpty {
                    Text(PhononText.localized(updater.status)).fixedSize(horizontal: false, vertical: true)
                }
                Link("Uses Gradium Phonon · gradium.ai", destination: URL(string: "https://gradium.ai/")!)
                Link("Andre's software catalogue", destination: URL(string: "https://onj.me/software/")!)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
    }
    private func openVoiceFile(_ url: URL) {
        guard url.isFileURL else { return }
        let ticket = UUID()
        incomingTicket = ticket
        Task {
            let draft = await Task.detached(priority: .userInitiated) { OpenedMacVoice(url: url) }.value
            guard incomingTicket == ticket else { return }
            incomingVoice = draft
            presentIncomingVoice()
        }
    }
    private func presentIncomingVoice() {
        guard incomingVoice != nil else { return }
        if managingLanguages { managingLanguages = false }
        else { managing = true }
    }
    private func languageName(_ locale: String) -> String {
        PhononText.voiceLanguage(locale)
    }
    private var previewField: some View {
        let revision = model.previewRevision
        return TextField("Test text", text: Binding(get: { model.text }, set: {
            model.editPreview($0, revision: revision)
        }), axis: .vertical)
        .lineLimit(3...6)
        .id(model.previewFieldID)
        .help("Enter or paste text to hear it with the selected preview voice.")
    }
}
