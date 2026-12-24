import Foundation

/// Translation: Gemini API first (needs the key from Settings),
/// free MyMemory fallback when there is no key or Gemini fails.
enum TranslationService {
    static func translate(text: String, from: Lang, to: Lang) async -> String? {
        let key = KeyStore.apiKey()
        if !key.isEmpty {
            let prompt = """
                Translate this \(from.name) text to \(to.name). \
                Return ONLY the translation, no explanation, no quotes, no extra text.

                \(text)
                """
            if let translated = try? await GeminiClient.generate(model: KeyStore.model(), apiKey: key, prompt: prompt),
               !translated.isEmpty {
                return translated
            }
        }
        return await myMemory(text: text, from: from.code2, to: to.code2)
    }

    /// Free, no-key fallback. Quality is lower than Gemini, but it keeps
    /// the app working before the user enters a key.
    static func myMemory(text: String, from: String, to: String) async -> String? {
        guard let query = text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://api.mymemory.translated.net/get?q=\(query)&langpair=\(from)|\(to)") else {
            return nil
        }
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let status = json["responseStatus"] as? Int, status == 200,
              let responseData = json["responseData"] as? [String: Any],
              var translated = responseData["translatedText"] as? String,
              !translated.isEmpty else {
            return nil
        }
        // MyMemory answers errors with a warning instead of a translation.
        if translated.uppercased().hasPrefix("MYMEMORY WARNING")
            || translated.uppercased() == "QUERY LENGTH LIMIT EXCEEDED" {
            return nil
        }
        // MyMemory sometimes echoes the percent-encoded query back
        // instead of a translation — decode it first.
        if let decoded = translated.removingPercentEncoding {
            translated = decoded
        }
        // An echo of the input is not a translation.
        if translated.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            == text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
           translated.rangeOfCharacter(from: .letters) != nil {
            return nil
        }
        return translated
    }
}
