struct PreviewSample {
    private(set) var text = Self.sample(for: "en-GB")
    private(set) var isCustom = false
    private(set) var revision = 0

    mutating func edit(_ text: String, revision: Int) {
        guard revision == self.revision, text != self.text else { return }
        self.text = text
        isCustom = true
    }

    mutating func follow(_ locale: String) {
        if !isCustom { reset(locale) }
    }

    mutating func reset(_ locale: String) {
        text = Self.sample(for: locale)
        isCustom = false
        revision += 1
    }

    static func sample(for locale: String) -> String {
        switch locale.prefix(2).lowercased() {
        case "de": return "Guten Tag! So klingt Phonon auf Deutsch."
        case "es": return "¡Hola! Así suena Phonon en español."
        case "fr": return "Bonjour ! Voici un aperçu de Phonon en français."
        case "pt": return "Olá! Este é um exemplo da voz do Phonon em português."
        case "it": return "Ciao! Ecco come suona Phonon in italiano."
        case "ar": return "مرحبًا! هذا مثال على صوت فونون بالعربية."
        case "fi": return "Hei! Tältä Phonon kuulostaa suomeksi."
        case "hi": return "नमस्ते! यह हिंदी में फ़ोनॉन की आवाज़ है।"
        case "ja": return "こんにちは。これは日本語の音声サンプルです。"
        case "ko": return "안녕하세요. 한국어 음성 예제입니다."
        case "nb", "no": return "Hei! Slik høres Phonon ut på norsk bokmål."
        case "nl": return "Hallo! Zo klinkt Phonon in het Nederlands."
        case "pl": return "Dzień dobry! Tak brzmi Phonon po polsku."
        case "sv": return "Hej! Så här låter Phonon på svenska."
        default: return "Hello! This is how Phonon sounds in English."
        }
    }
}
