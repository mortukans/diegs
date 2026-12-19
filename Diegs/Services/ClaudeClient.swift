import Foundation
import UIKit

/// Calls the Claude Messages API directly over HTTPS. The API key is the user's own,
/// kept in the iPhone Keychain and sent only to api.anthropic.com.
struct ClaudeClient {
    enum ClaudeError: LocalizedError {
        case noKey
        case http(Int, String)
        case network(URLError)
        case refused
        case truncated
        case badResponse

        var errorDescription: String? {
            switch self {
            case .noKey: return "Ievadi Claude API atslēgu iestatījumos (zobrats sākuma ekrānā)."
            case .network(let error):
                switch error.code {
                case .notConnectedToInternet, .dataNotAllowed: return "Nav interneta savienojuma."
                case .timedOut: return "AI atbildēja pārāk ilgi. Pamēģini vēlreiz."
                default: return "Savienojums pārtrūka. Pamēģini vēlreiz un neaizver aplikāciju, kamēr AI domā."
                }
            case .http(let code, let message):
                if code == 402 || message.localizedCaseInsensitiveContains("credit balance") {
                    return "Anthropic kontā beidzies kredīts. Papildini to console.anthropic.com → Billing."
                }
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
        // Own key (Settings) wins; otherwise the test-build key baked in by CI.
        guard let key = Keychain.apiKey ?? BundledKey.value, !key.isEmpty else { throw ClaudeError.noKey }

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

        let (data, status) = try await send(request)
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

    /// Sends the request, trying again after a dropped connection or a busy server.
    /// Asks iOS for extra time so a short switch to another app does not cut it off.
    private static func send(_ request: URLRequest) async throws -> (Data, Int) {
        let background = await BackgroundTime.begin()
        defer { Task { await background.end() } }

        var attempt = 0
        while true {
            attempt += 1
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard status >= 500, attempt < 3 else { return (data, status) }
            } catch let error as URLError {
                guard error.code == .networkConnectionLost, attempt < 3 else {
                    throw ClaudeError.network(error)
                }
            }
            try await Task.sleep(nanoseconds: UInt64(attempt) * 2_000_000_000)
        }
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

/// Wraps UIKit's background-time request so it always ends exactly once.
@MainActor
private final class BackgroundTime {
    private var id: UIBackgroundTaskIdentifier = .invalid

    static func begin() -> BackgroundTime {
        let time = BackgroundTime()
        time.id = UIApplication.shared.beginBackgroundTask { [weak time] in
            MainActor.assumeIsolated { time?.end() }
        }
        return time
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
