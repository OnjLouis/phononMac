import SwiftUI

struct MacReadingFallbackPicker: View {
    let voices: [VoiceDefinition]
    @Environment(\.dismiss) private var dismiss
    @State private var language: String
    @State private var voice: String

    init(voices: [VoiceDefinition]) {
        self.voices = voices
        let current = VoiceCatalog.readingFallback(in: voices)
        _language = State(initialValue: current?.locale ?? voices.first?.locale ?? "")
        _voice = State(initialValue: current?.id ?? "")
    }

    private var languages: [String] { Set(voices.map(\.locale)).sorted { name($0) < name($1) } }
    private var selected: Binding<String> {
        Binding(get: {
            voices.contains { $0.id == voice && $0.locale == language } ? voice : ""
        }, set: { id in
            voice = id
            VoiceCatalog.setReadingFallback(id)
        })
    }
    private func name(_ locale: String) -> String {
        locale == "characters" || locale == "en"
            ? "English Character Voices"
            : Locale.current.localizedString(forIdentifier: locale) ?? locale
    }
    var body: some View {
        Form {
            Picker("Fallback language", selection: $language) {
                ForEach(languages, id: \.self) { Text(name($0)).tag($0) }
            }
            Picker("Fallback voice", selection: selected) {
                Text("None").tag("")
                ForEach(voices.filter { $0.locale == language }) { voice in
                    Text(voice.name).tag(voice.id)
                }
            }
            Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
        }
        .padding(20)
        .frame(minWidth: 390)
    }
}
