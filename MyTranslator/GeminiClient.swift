import Foundation

/// Minimal Gemini API client (generateContent, one-shot), async/await.
/// Adapted from the AIKeyboard project's GeminiClient (same request shape
/// that already works there): API key in the x-goog-api-key header,
/// temperature 0.2, plain-text first candidate back.
enum GeminiClient {
    enum GeminiError: LocalizedError {
        case missingKey
        case badStatus(Int, String)
        case badResponse
        case emptyResult

        var errorDescription: String? {
            switch self {
            case .missingKey:
                return "Chưa có API key."
            case .badStatus(let code, let body):
                return "Gemini trả lỗi \(code): \(body)"
            case .badResponse:
                return "Không đọc được kết quả từ Gemini."
            case .emptyResult:
                return "Gemini không trả về chữ nào."
            }
        }
    }

    static func generate(model: String, apiKey: String, prompt: String) async throws -> String {
        guard !apiKey.isEmpty else { throw GeminiError.missingKey }
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent") else {
            throw GeminiError.badResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30

        let body: [String: Any] = [
            "contents": [["parts": [["text": prompt]]]],
            "generationConfig": ["temperature": 0.2, "maxOutputTokens": 512]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            let text = String(data: data, encoding: .utf8) ?? ""
            throw GeminiError.badStatus(http.statusCode, String(text.prefix(300)))
        }
        guard
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let candidates = json["candidates"] as? [[String: Any]],
            let first = candidates.first,
            let content = first["content"] as? [String: Any],
            let parts = content["parts"] as? [[String: Any]]
        else {
            throw GeminiError.badResponse
        }
        let text = parts.compactMap { $0["text"] as? String }
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw GeminiError.emptyResult }
        return text
    }
}
