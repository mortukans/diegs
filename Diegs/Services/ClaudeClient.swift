import Foundation

/// Calls the Claude Messages API directly over HTTPS. The API key is the user's own,
/// kept in the iPhone Keychain and sent only to api.anthropic.com.
struct ClaudeClient {
    enum ClaudeError: LocalizedError {
        case noKey
        case http(Int, String)
        case refused
        case truncated
        case badResponse

        var errorDescription: String? {
            switch self {
            case .noKey: return "Ievadi Claude API atslēgu iestatījumos (zobrats sākuma ekrānā)."
            case .http(let code, let message):
                switch code {
                case 401: return "API atslēga nav derīga. Pārbaudi to iestatījumos."
                case 429: return "Pārāk daudz pieprasījumu. Pamēģini pēc brīža."
                case 529, 503: return "Claude šobrīd ir pārslogots. Pamēģini pēc brīža."
                default: return "Kļūda (\(code)): \(message)"
                }
            case .refused: return "AI atteicās atbildēt uz šo pieprasījumu."
            case .truncated: return "Atbilde bija par garu. Pamēģini vēlreiz."
            case .badResponse: return "Neizdevās nolasīt AI atbildi. Pamēģini vēlreiz."
            }
        }
    }

    static let model = "claude-opus-5-5"
    private static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    /// Sends one request and returns the JSON object Claude produced, constrained to `schema`.
    static func json(system: String,
                     content: [[String: Any]],
                     schema: [String: Any],
                     effort: String = "low") async throws -> Data {
        guard let key = Keychain.apiKey, !key.isEmpty else { throw ClaudeError.noKey }

        let body: [String: Any] = [
            "model": model,
            "max_tokens": 16000,
            "system": system,
            "messages": [["role": "user", "content": content]],
            "output_config": [
                "effort": effort,
                "format": ["type": "json_schema", "schema": schema]
            ],
            "fallbacks": "default"
        ]

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 180
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]

        guard status == 200, let object else {
            let message = ((object?["error"] as? [String: Any])?["message"] as? String) ?? "nezināma kļūda"
            throw ClaudeError.http(status, message)
        }

        switch object["stop_reason"] as? String {
        case "refusal": throw ClaudeError.refused
        case "max_tokens": throw ClaudeError.truncated
        default: break
        }

        let blocks = object["content"] as? [[String: Any]] ?? []
        let text = blocks
            .filter { ($0["type"] as? String) == "text" }
            .compactMap { $0["text"] as? String }
            .joined()
        guard let out = text.data(using: .utf8), !text.isEmpty else { throw ClaudeError.badResponse }
        return out
    }

    static func text(_ string: String) -> [String: Any] {
        ["type": "text", "text": string]
    }

    static func image(jpeg: Data) -> [String: Any] {
        ["type": "image",
         "source": ["type": "base64", "media_type": "image/jpeg", "data": jpeg.base64EncodedString()]]
    }

    /// Checks that the stored key works with a tiny request.
    static func ping() async throws {
        let schema: [String: Any] = [
            "type": "object",
            "properties": ["ok": ["type": "boolean"]],
            "required": ["ok"],
            "additionalProperties": false
        ]
        _ = try await json(system: "Atbildi tikai ar JSON.", content: [text("Vai savienojums strādā?")], schema: schema)
    }
}
