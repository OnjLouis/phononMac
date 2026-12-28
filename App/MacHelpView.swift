import SwiftUI
import AppKit

struct MacHelpView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading) {
            Text("Phonon Help").font(.headline)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(PhononText.format("What's new in %1$@", Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")).font(.headline).accessibilityAddTraits(.isHeader)
                    Text("Full dates with slashes are easier to understand in all 15 languages. Polish scores and ratios use more natural wording.")
                    Text(PhononText.format("What's new in %1$@", "2.0.15")).font(.headline).accessibilityAddTraits(.isHeader)
                    Text("Clearer German recording names and numbers, improved fractions and scores in more languages, and more natural sentence breaks.")
                    Text(PhononText.format("What's new in %1$@", "2.0.14")).font(.headline).accessibilityAddTraits(.isHeader)
                    Text("French voices read list positions such as 11 sur 33 more clearly.")
                    Text(PhononText.format("What's new in %1$@", "2.0.13")).font(.headline).accessibilityAddTraits(.isHeader)
                    Text("Choose App language on the main screen to change menus and Help. This does not change the speaking voice.")
                    Text("Downloaded languages now read emoji names. Arabic and French pronunciation has improved, including Arabic letter names and vowel marks.")
                    Text("The language and voice menus now fit narrower windows.")
                    Text("Use with VoiceOver").font(.headline).accessibilityAddTraits(.isHeader)
                    Text("In VoiceOver Utility, choose Speech and select a Phonon voice. Use VoiceOver Utility to set a voice for another language.")
                    Text("Pause length adjusts longer gaps within Phonon speech, including in VoiceOver. Default keeps the original timing.")
                    Text("Ignore system pitch changes keeps Phonon at the voice's natural pitch, including when VoiceOver requests a pitch change for capital letters. Rate and volume are unaffected.")
                    Text("Preview selections in this app do not change your selected VoiceOver voice. Keep another working voice available in your rotor.")
                    Text("Phonon language fallback only applies to text sent to a Phonon voice. It does not replace a voice VoiceOver has already chosen. Phonon follows language tags and can distinguish different scripts, but does not guess between languages that share a script.")
                    Text("Voices and controls").font(.headline).accessibilityAddTraits(.isHeader)
                    Text("Use VoiceOver's speech settings or rotor for speaking rate and pitch. Neural speech can occasionally misread letters, numbers or unfamiliar names.")
                    Text("Changing languages keeps any text you entered in the preview. Choose Reset Sample to restore the built-in sample for the current language.")
                    Text("Use Command+T to test the voice and Command+R to reset the sample.")
                    Text("Downloadable languages").font(.headline).accessibilityAddTraits(.isHeader)
                    Text("Preparation takes extra storage and runs once per language. Keep Phonon open while it prepares. Imported voices for downloaded languages and the backup speech engine use the CPU.")
                    Text("Status shows the last engine used for the selected preview model. Manage Languages shows the last engine for each downloaded language. Core ML can use the CPU and Neural Engine; this does not measure battery use.")
                    Text("Open Manage Languages to see sizes and availability. Installed packs appear first. Check the packs you want, then choose Download Selected or Remove Selected. A checkmark selects a pack; Installed means it is already on your device.")
                    Text("Downloads continue while Phonon is running if you close the dialog. Phonon announces when each language is ready. Downloaded voices work offline after they are installed.")
                    Text("Imported voices").font(.headline).accessibilityAddTraits(.isHeader)
                    Text("Open Manage Imported Voices, choose Add Voice, and pick a compatible .safetensors file. Preview Voice uses an English sample until you choose a language. Give the voice a name and choose its spoken language before importing.")
                    Text("Open a compatible .safetensors file in Finder to import a voice.")
                    Text("Select an imported voice and choose Change Language to correct its language without replacing it.")
                    Text("To remove a voice, select it in Manage Imported Voices and choose Remove Voice. If VoiceOver still lists a removed voice, remove that entry from your rotor.")
                    Text("Privacy").font(.headline).accessibilityAddTraits(.isHeader)
                    Text("Speech is generated on your device. Phonon does not send text or audio to a server, collect analytics, use advertising or require an account. Optional pack downloads contact GitHub. Your preview voice and language are saved locally; preview text is not saved.")
                    Text("Credits and licence").font(.headline).accessibilityAddTraits(.isHeader)
                    Text("Uses Gradium Phonon. Created by Andre Louis with development assistance from OpenAI Codex. Thanks to Gradium, NV Access and Sonic's contributors.")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            }
            PreviewActionLayout {
                Button("Open Full Manual in English") {
                    if let url = Bundle.main.url(forResource: "Manual", withExtension: "html") {
                        NSWorkspace.shared.open(url)
                    }
                }.help("View the full English manual in your browser.")
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(minWidth: 440, idealWidth: 600, minHeight: 320, idealHeight: 580)
    }
}
