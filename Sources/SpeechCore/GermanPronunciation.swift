import Foundation

/// Text-only workarounds for verified mispronunciations of isolated German
/// words. Keep them out of ordinary prose and explicit spelling requests.
enum GermanPronunciation {
    // Only whole, unambiguous product-version strings and simple filenames.
    // Keep every original digit and every stem character in the speech prompt.
    private static let macOSVersion = try! NSRegularExpression(pattern: #"\A(?:macOS|Mac OS)\h+([0-9]{1,3}(?:\.[0-9]{1,3}){1,2})\z"#)
    private static let wavFilename = try! NSRegularExpression(pattern: #"\A([\p{L}\p{N}][\p{L}\p{M}\p{N}_-]{0,119})\.wav\z"#, options: .caseInsensitive)

    // VoiceOver can expand an underscore to "Unterstrich" and insert several
    // spaces. Match only the entire known phrase, never arbitrary prose.
    private static let soundSearchExcerpt = try! NSRegularExpression(pattern: #"\AGeräuschesuche\h+(?:_|Unterstrich)\h+Ausschnitte\z"#)

    // A repeated ordinal adjective after the first numeric marker is strong
    // evidence of enumeration in a whole plain-text line. Leave ambiguous
    // ordinals (dates, titles and arbitrary nouns) to their existing path.
    private static let redundantFirstOrdinal = try! NSRegularExpression(pattern: #"\A1\.\h+(Erst(?:e|er|es)\h+[^\r\n]+)\z"#)

    static func isolatedPrompt(_ text: String, allowsJetteCandidates: Bool = false) -> String? {
        let range = NSRange(text.startIndex..., in: text)
        if let match = redundantFirstOrdinal.firstMatch(in: text, range: range), let label = Range(match.range(at: 1), in: text) {
            return "Erstens. " + text[label]
        }
        if soundSearchExcerpt.firstMatch(in: text, range: range) != nil {
            return "Geräuschesuche Unterstrich, Ausß Schnítte"
        }
        if let match = macOSVersion.firstMatch(in: text, range: range), let version = Range(match.range(at: 1), in: text) {
            return "Mac OS " + text[version].replacingOccurrences(of: ".", with: " Punkt ")
        }
        if let match = wavFilename.firstMatch(in: text, range: range), let stem = Range(match.range(at: 1), in: text) {
            return text[stem] + " Punkt Weh Ah Fau"
        }
        return (allowsJetteCandidates ? (usAddressPrompt(text) ?? jetteSentencePrompt(text)) : nil) ?? confirmedIdentifierPrompt(text) ?? punctuatedLexicalPrompt(text, allowsJetteCandidates: allowsJetteCandidates) ?? lexicalListPrompt(text, allowsJetteCandidates: allowsJetteCandidates)
    }

    // A native listener confirmed seven address fixtures, including an
    // address with repeated and leading zeroes. Restrict the workaround to Jette, explicit address structures
    // and exact fields: never reinterpret arbitrary five-digit German numbers.
    // Preserve zeroes and order; expand the trailing street abbreviation only
    // inside a house-number/street label (not St. as a saint/title elsewhere).
    private static let usStateCodes: Set<String> = Set("AL AK AZ AR CA CO CT DE FL GA HI ID IL IN IA KS KY LA ME MD MA MI MN MS MO MT NE NV NH NJ NM NY NC ND OH OK OR PA RI SC SD TN TX UT VT VA WA WV WI WY DC".split(separator: " ").map(String.init))
    private static let usAddress = try! NSRegularExpression(pattern: #"\A([0-9]{1,6})\h+([\p{Lu}][\p{L}\p{M}'’\-]*(?:\h+[\p{Lu}][\p{L}\p{M}'’\-]*){0,5})\h+St(?:reet|\.)?,\h*(?:PMB\h+([0-9]{1,6}),\h*)?([\p{Lu}][\p{L}\p{M}'’\-]*(?:\h+[\p{Lu}][\p{L}\p{M}'’\-]*){0,5}),\h*([A-Z]{2})\h+([0-9]{5})\z"#)
    private static let usStreet = try! NSRegularExpression(pattern: #"\A([0-9]{1,6})\h+([\p{Lu}][\p{L}\p{M}'’\-]*(?:\h+[\p{Lu}][\p{L}\p{M}'’\-]*){0,5})\h+St(?:reet|\.)?\z"#)
    private static let usPostalTail = try! NSRegularExpression(pattern: #"\A([\p{Lu}][\p{L}\p{M}'’\-]*(?:\h+[\p{Lu}][\p{L}\p{M}'’\-]*){0,5}),\h*([A-Z]{2})\h+([0-9]{5})\z"#)
    private static let usMailbox = try! NSRegularExpression(pattern: #"\APMB\h+([0-9]{1,6})\z"#)
    private static let germanDigits = ["null", "eins", "zwei", "drei", "vier", "fünf", "sechs", "sieben", "acht", "neun"]

    private static func usAddressPrompt(_ text: String) -> String? {
        guard text.utf16.count <= 200 else { return nil }
        let prefix = "Die Adresse lautet "
        let hasPrefix = text.hasPrefix(prefix) && text.hasSuffix(".")
        let core = hasPrefix ? String(text.dropFirst(prefix.count).dropLast()) : text
        let range = NSRange(core.startIndex..., in: core)
        func field(_ match: NSTextCheckingResult, _ index: Int) -> String? {
            Range(match.range(at: index), in: core).map { String(core[$0]) }
        }
        func digits(_ value: String) -> String {
            // Adjacent repeats were swallowed by the acoustic screening. A
            // short comma boundary was confirmed by the native listener in
            // the 001 Example St. / PMB 00007 / Boston MA 02108 fixture.
            let repeated = zip(value, value.dropFirst()).contains { $0.0 == $0.1 }
            return value.compactMap { $0.wholeNumberValue.map { germanDigits[$0] } }.joined(separator: repeated ? ", " : " ")
        }
        func letters(_ value: String) -> String { value.map(String.init).joined(separator: " ") }
        if let m = usAddress.firstMatch(in: core, range: range), let house = field(m, 1), let street = field(m, 2),
           let city = field(m, 4), let state = field(m, 5), usStateCodes.contains(state), let zip = field(m, 6) {
            var parts = [digits(house) + " " + street + " Street"]
            if let mailbox = field(m, 3) { parts.append("P M B " + digits(mailbox)) }
            parts.append(city); parts.append(letters(state) + " " + digits(zip))
            let spoken = parts.joined(separator: ", ")
            return hasPrefix ? prefix + spoken + "." : spoken
        }
        guard !hasPrefix else { return nil }
        if let m = usStreet.firstMatch(in: core, range: range), let house = field(m, 1), let name = field(m, 2) {
            return digits(house) + " " + name + " Street"
        }
        if let m = usPostalTail.firstMatch(in: core, range: range), let city = field(m, 1), let state = field(m, 2),
           usStateCodes.contains(state), let zip = field(m, 3) {
            return city + ", " + letters(state) + " " + digits(zip)
        }
        if let m = usMailbox.firstMatch(in: core, range: range), let box = field(m, 1) {
            return "P M B " + digits(box)
        }
        return nil
    }

    // The following whole labels were misread with altered numeric values or
    // missing segments. A native German VoiceOver user verified each replacement
    // both isolated and within a neutral sentence, on the same local test voice.
    // Do not infer a general rule for arbitrary version numbers, brands, legal
    // references, medical codes, paths or mixed-language prose from six cases.
    private static let confirmedIdentifiers: [(String, String)] = [
        ("BITV 2.0", "Bit Fau zwei Punkt null"),
        ("DAISY 2.02", "Daisy zwei Punkt null zwei"),
        ("C24 Bank", "C vierundzwanzig Bank"),
        ("Check24", "Check vierundzwanzig"),
        ("ICD-10-GM", "I C D zehn G M"),
        // MIDI: isolated hearing confirmation; sentence reference also screened offline.
        ("MIDI 2.0", "MIDI zwei Punkt null"),
    ]

    private static let identifierWrappers = CharacterSet(charactersIn: " ,.;!?\"„“”‚‘«»()[]\t\r\n")
    private static func confirmedIdentifierPrompt(_ text: String) -> String? {
        for (original, prompt) in confirmedIdentifiers {
            if text == original { return prompt }
            // This complete neutral sentence was itself heard and verified.
            if text == "Der Begriff lautet " + original + "." {
                return "Der Begriff lautet " + prompt + "."
            }
            // Preserve only benign exterior punctuation, including around §§.
            // A slash, hash, extra section sign, colon or another digit is not
            // a wrapper: its meaning may be an address, code or other identifier.
            guard let match = text.range(of: original),
                  String(text[..<match.lowerBound]).unicodeScalars.allSatisfy(identifierWrappers.contains),
                  String(text[match.upperBound...]).unicodeScalars.allSatisfy(identifierWrappers.contains) else { continue }
            return String(text[..<match.lowerBound]) + prompt + String(text[match.upperBound...])
        }
        return nil
    }

    // Keep punctuation and symbols exactly as supplied by the caller. Only
    // a known complete lexical entry may be replaced, never a substring of
    // a filename, an address, a number, an inflected word or a sentence.
    private static let edgeCharacters = CharacterSet.punctuationCharacters
        .union(.symbols).union(.whitespacesAndNewlines)

    private static func punctuatedLexicalPrompt(_ text: String, allowsJetteCandidates: Bool = false) -> String? {
        if let prompt = lexicalPrompt(text, allowsJetteCandidates: allowsJetteCandidates) { return prompt }
        guard let first = text.rangeOfCharacter(from: edgeCharacters.inverted),
              let last = text.rangeOfCharacter(from: edgeCharacters.inverted, options: .backwards),
              let prompt = lexicalPrompt(String(text[first.lowerBound..<last.upperBound]), allowsJetteCandidates: allowsJetteCandidates) else { return nil }
        return String(text[..<first.lowerBound]) + prompt + String(text[last.upperBound...])
    }

    // A pasted/read list of short, known lexical items can arrive as one
    // request. Require every item to be an exact known entry, and retain all
    // original delimiters. Ordinary sentences and mixed/unknown lists retain
    // their established pronunciation path.
    private static let lexicalListSeparator = try! NSRegularExpression(pattern: #"[,;\s]+"#)
    private static func lexicalListPrompt(_ text: String, allowsJetteCandidates: Bool = false) -> String? {
        let separators = lexicalListSeparator.matches(in: text, range: NSRange(text.startIndex..., in: text))
        guard !separators.isEmpty else { return nil }
        var result = ""
        var start = text.startIndex
        var correctedItems = 0
        func itemPrompt(_ item: String) -> String? {
            if item.rangeOfCharacter(from: edgeCharacters.inverted) == nil { return item }
            guard let corrected = punctuatedLexicalPrompt(item, allowsJetteCandidates: allowsJetteCandidates) else { return nil }
            correctedItems += 1
            return corrected
        }
        for separator in separators {
            guard let range = Range(separator.range, in: text),
                  let prompt = itemPrompt(String(text[start..<range.lowerBound])) else { return nil }
            result += prompt + text[range]
            start = range.upperBound
        }
        guard let tail = itemPrompt(String(text[start...])), correctedItems >= 2 else { return nil }
        return result + tail
    }

    // These local next-round candidates are intentionally restricted to the
    // Jette model. Four-voice screening showed that some of the replacements
    // harm otherwise correct Svea, Mirko and Nele outputs. Short letter groups
    // get the existing German letter-name prompts as an unambiguous fallback;
    // pure fricative reproduction still needs a native listener's confirmation.
    // Uppercase notification labels can be interpreted as letter strings.
    // These are exact known app names, screened against their ordinary spelling
    // both isolated and in a short notification. Do not downcase arbitrary
    // acronyms, mixed case, URLs, paths, identifiers, or ordinary prose.
    private static let jetteAppNames: [String: String] = [
        "CHATGPT": "Chat GPT", "ChatGPT": "Chat GPT", "FACEBOOK": "Facebook",
        "APPLE MUSIC": "Apple Music", "APPLE MAIL": "Apple Mail",
        "MESSENGER": "Messenger", "OUTLOOK": "Outlook", "FIREFOX": "Firefox",
        "ONEDRIVE": "OneDrive", "PRO TOOLS": "Pro Tools", "VOICEOVER": "VoiceOver",
        "APP STORE": "App Store", "TESTFLIGHT": "TestFlight",
    ]

    private static func jetteCandidate(_ text: String) -> String? {
        if let app = jetteAppNames[text] { return app }
        switch text {
        case "qu", "Qu", "QU": return "Kuh-U"
        case "ch", "Ch", "CH", "sch", "Sch", "SCH":
            guard let names = SpellingData.prompts["de"] else { return nil }
            return text.lowercased().compactMap { names[$0] }.joined(separator: " ")
        case "quer": return "kwer"
        case "Quer": return "Kwer"
        case "Quelle", "quelle": return "Kwellle"
        case "Querverweis": return "Kwehr-Verweis"
        case "Querschnitt": return "Kwer-Schnitt"
        case "Querflöte": return "Kwehr-Flöte"
        case "Quittung": return "Kwitthung"
        // Djaws was confirmed in isolation by the native user; other voices
        // and sentence contexts need their own listening validation.
        case "JAWS", "Jaws": return "Djaws"
        case "Quiche": return "Kiesch"
        case "Des": return "Dess"
        case "Des-Dur": return "Dess-Dur"
        default: return nil
        }
    }

    // Whole sentences heard by the German tester. In particular, do not
    // replace ambiguous isolated Queue (the billiards noun has another sound),
    // lowercase des, or a token inside a path or a foreign-language request.
    private static func jetteSentencePrompt(_ text: String) -> String? {
        // Only the complete notification-label examples, not arbitrary
        // descriptions or a case change inside a filename or URL.
        for suffix in [" Neue Nachricht", ": Neue Nachricht"] where text.hasSuffix(suffix) {
            let name = String(text.dropLast(suffix.count))
            if let app = jetteAppNames[name] { return app + suffix }
        }
        switch text {
        case "Ich verwende JAWS.", "Ich verwende Jaws.": return "Ich verwende Djaws."
        case "Heute essen wir Quiche.": return "Heute essen wir Kiesch."
        case "Die Queue enthält drei Aufgaben.": return "Die Kjuu enthält drei Aufgaben."
        default: return nil
        }
    }

    // A standalone known label followed by a spaced dash and an explanation.
    // Keep the corrected word isolated acoustically: the native normalizer
    // removes the dash, so adding a comma alone cannot reliably stabilize it.
    // Never recognize an arbitrary preceding sentence or a substring.
    static func contextLabelPrompt(_ text: String) -> String? {
        switch text {
        case "ch", "Ch", "CH": return "Zeh, Hah"
        case "sch", "Sch", "SCH": return "Ess, Zeh, Hah"
        // This form is a local candidate for the comment case only.
        case "bequem", "Bequem": return "bekwem"
        default: return lexicalPrompt(text, allowsJetteCandidates: true)
        }
    }

    // Deselection can concern a list of known lexical entries. Preserve all
    // original punctuation and symbols, including compounds such as VoiceOver-Ansage.
    // Match entire known entries only. Unknown words abort the list rewrite.
    private static let caretListTokens = try! NSRegularExpression(pattern: #"[\p{L}\p{M}\p{N}]+"#)
    static func caretLexicalPrompt(_ text: String) -> String? {
        if let direct = contextLabelPrompt(text) ?? punctuatedLexicalPrompt(text, allowsJetteCandidates: true) ?? lexicalListPrompt(text, allowsJetteCandidates: true) { return direct }
        guard text.utf16.count <= 120 else { return nil }
        let source = text as NSString
        let tokens = caretListTokens.matches(in: text, range: NSRange(location: 0, length: source.length)).map(\.range)
        guard (2...40).contains(tokens.count) else { return nil }
        let separators = CharacterSet.punctuationCharacters.union(.symbols).union(.whitespacesAndNewlines)
        // Bounded backwards dynamic programming selects the longest exact
        // known entries that cover every token; no arbitrary substring rules.
        var solutions: [Int: String] = [tokens.count: ""]
        for start in tokens.indices.reversed() {
            for end in (start..<tokens.count).reversed() {
                guard let suffix = solutions[end + 1] else { continue }
                let begin = tokens[start].location
                let finish = NSMaxRange(tokens[end])
                let phrase = source.substring(with: NSRange(location: begin, length: finish - begin))
                guard let prompt = contextLabelPrompt(phrase) else { continue }
                let nextStart = end + 1 < tokens.count ? tokens[end + 1].location : source.length
                let delimiter = source.substring(with: NSRange(location: finish, length: nextStart - finish))
                guard delimiter.unicodeScalars.allSatisfy(separators.contains) else { continue }
                solutions[start] = prompt + delimiter + suffix
                break
            }
        }
        guard let body = solutions[0] else { return nil }
        let prefix = source.substring(to: tokens[0].location)
        guard prefix.unicodeScalars.allSatisfy(separators.contains) else { return nil }
        return prefix + body
    }

    private static func lexicalPrompt(_ text: String, allowsJetteCandidates: Bool = false) -> String? {
        if allowsJetteCandidates, let candidate = jetteCandidate(text) { return candidate }
        switch text {
        case "unmerklich", "Unmerklich": return "unmärklich"
        case "ihm", "Ihm": return "iehm"
        case "Bindestrich": return "Binde-strich"
        case "Zahlenaussprache": return "Zahlen-Aus-schprache"
        case "Aussprache": return "Aus-schprache"
        case "plump", "Plump": return "plumpp"
        case "Eintausend", "eintausend": return "Ein-tausend"
        case "Einhundert", "einhundert": return "Ein-hundert"
        case "Claude": return "Klohd"
        case "macOS": return "Mac OS"
        case "Ausschnitte": return "Ausß Schnítte"
        case "VoiceOver-Ansage": return "VoiceOver An-sa-ge"
        case "VoiceOver-Ansage.": return "VoiceOver An-sa-ge."
        case "Fischchen": return "Fisch-chjen"
        case "Teststimme": return "Tsst–Stímme"
        case "Milchschokolade": return "Mílćhh—Schokolade"
        case "Milchschlauch": return "Mílćhh—Schlauch"
        case "Geräuschschleife": return "Geräusch,Schllaìfe"
        case "Dateiendung": return "Datei Endung"
        case "Eingabeecho": return "Eingabe—Echo"
        case "Farbumkehr": return "Farp—Umkehr"
        default: return nil
        }
    }
}
