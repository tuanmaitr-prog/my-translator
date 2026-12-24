import Foundation

/// On-device storage for the Gemini API key, model and speech rate.
/// Single-app project, so plain standard UserDefaults is enough —
/// no App Group is needed (unlike the keyboard project).
///
/// The API key is NEVER hardcoded anywhere in this project. The user
/// types it once in Settings (gear icon) and it stays on the device.
enum KeyStore {
    static let apiKeyKey = "geminiApiKey"
    static let modelKey = "geminiModel"
    static let rateKey = "speechRate"

    /// Current free-tier Gemini flash model. gemini-2.0-flash was shut
    /// down by Google on 1 Jun 2026; gemini-2.5-flash routes to
    /// gemini-3.5-flash-lite since 1 Dec 2026. Editable in Settings.
    static let defaultModel = "gemini-3.5-flash-lite"

    static func apiKey() -> String {
        UserDefaults.standard.string(forKey: apiKeyKey) ?? ""
    }

    static func model() -> String {
        let saved = UserDefaults.standard.string(forKey: modelKey) ?? ""
        // A model saved before it was retired (1.x / 2.x) now 404s —
        // migrate it to the current default instead of failing silently.
        if saved.isEmpty || saved.hasPrefix("gemini-1.") || saved.hasPrefix("gemini-2.") {
            if !saved.isEmpty {
                UserDefaults.standard.set(defaultModel, forKey: modelKey)
            }
            return defaultModel
        }
        return saved
    }

    static func speechRate() -> Double {
        let rate = UserDefaults.standard.double(forKey: rateKey)
        return rate == 0 ? 1.0 : rate
    }

    static func save(apiKey: String, model: String, speechRate: Double) {
        UserDefaults.standard.set(apiKey, forKey: apiKeyKey)
        UserDefaults.standard.set(model, forKey: modelKey)
        UserDefaults.standard.set(speechRate, forKey: rateKey)
    }
}
