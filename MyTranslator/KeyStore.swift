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

    /// Free-tier Gemini flash model. Editable in Settings.
    static let defaultModel = "gemini-2.0-flash"

    static func apiKey() -> String {
        UserDefaults.standard.string(forKey: apiKeyKey) ?? ""
    }

    static func model() -> String {
        let model = UserDefaults.standard.string(forKey: modelKey) ?? ""
        return model.isEmpty ? defaultModel : model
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
