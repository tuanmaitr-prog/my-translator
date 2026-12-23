import Foundation

/// One language in a pair: how Speech, TTS and the MyMemory fallback
/// each want to see it.
struct Lang {
    /// BCP 47 id for SFSpeechRecognizer, e.g. "vi-VN".
    let bcp47: String
    /// ISO 639-1 code for MyMemory, e.g. "vi".
    let code2: String
    /// Display name in Vietnamese.
    let name: String
    /// Preferred TTS voice locale.
    let tts: String
    /// Fallback TTS voice locale if the preferred one is not installed.
    let ttsFallback: String

    static let vietnamese = Lang(bcp47: "vi-VN", code2: "vi", name: "Tiếng Việt",
                                 tts: "vi-VN", ttsFallback: "vi-VN")
    static let spanish = Lang(bcp47: "es-MX", code2: "es", name: "Tây Ban Nha",
                              tts: "es-MX", ttsFallback: "es-ES")
    static let english = Lang(bcp47: "en-US", code2: "en", name: "Tiếng Anh",
                              tts: "en-US", ttsFallback: "en-US")
}

/// The language pair the conversation uses. The app listens for one side,
/// translates to the other, then swaps — turn by turn.
enum LanguagePair: String, CaseIterable, Identifiable {
    case viEs
    case viEn
    case enEs

    var id: String { rawValue }

    var label: String {
        switch self {
        case .viEs: return "Việt ↔ Tây Ban Nha"
        case .viEn: return "Việt ↔ Anh"
        case .enEs: return "Anh ↔ Tây Ban Nha"
        }
    }

    var first: Lang {
        switch self {
        case .viEs, .viEn: return .vietnamese
        case .enEs: return .english
        }
    }

    var second: Lang {
        switch self {
        case .viEs: return .spanish
        case .viEn: return .english
        case .enEs: return .spanish
        }
    }

    /// The other side of the pair.
    func other(of lang: Lang) -> Lang {
        lang.code2 == first.code2 ? second : first
    }

    static func load() -> LanguagePair {
        LanguagePair(rawValue: UserDefaults.standard.string(forKey: "languagePair") ?? "") ?? .viEs
    }

    func save() {
        UserDefaults.standard.set(rawValue, forKey: "languagePair")
    }
}

/// A canned quick phrase, stored in all three languages so tapping it
/// speaks it immediately in the other person's language — no API call.
struct QuickPhrase: Identifiable {
    let id = UUID()
    let label: String
    let vi: String
    let en: String
    let es: String

    func text(for code2: String) -> String {
        switch code2 {
        case "vi": return vi
        case "en": return en
        default: return es
        }
    }

    static let all: [QuickPhrase] = [
        QuickPhrase(label: "Giá bao nhiêu?", vi: "Giá bao nhiêu?",
                    en: "How much is it?", es: "¿Cuánto cuesta?"),
        QuickPhrase(label: "Taxi", vi: "Cho tôi đi taxi đến đây.",
                    en: "Please take me here by taxi.", es: "Llévame aquí en taxi, por favor."),
        QuickPhrase(label: "Kỹ thuật viên", vi: "Tôi là kỹ thuật viên kiểm tra máy bay.",
                    en: "I am an aircraft inspection technician.",
                    es: "Soy técnico de inspección de aeronaves."),
        QuickPhrase(label: "Đợi một chút", vi: "Đợi tôi một chút.",
                    en: "Wait a moment, please.", es: "Espera un momento, por favor."),
        QuickPhrase(label: "Cảm ơn", vi: "Cảm ơn bạn.",
                    en: "Thank you.", es: "Gracias."),
        QuickPhrase(label: "Nói chậm lại", vi: "Nói chậm lại giúp tôi.",
                    en: "Please speak more slowly.", es: "Habla más despacio, por favor."),
        QuickPhrase(label: "Khách sạn", vi: "Khách sạn của tôi ở đâu?",
                    en: "Where is my hotel?", es: "¿Dónde está mi hotel?"),
        QuickPhrase(label: "Tính tiền", vi: "Cho tôi tính tiền.",
                    en: "The bill, please.", es: "La cuenta, por favor."),
    ]
}
