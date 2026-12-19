import Foundation

/// Test-build fallback Claude API key, so TestFlight testers can use the AI features
/// without their own key. This file is committed EMPTY; the TestFlight CI job overwrites
/// `encoded` from the ANTHROPIC_API_KEY GitHub secret (base64) just before building.
/// The key is never in the repo. Anyone with the .ipa could still extract it — use a
/// dedicated key with a spend limit and revoke it when testing ends.
enum BundledKey {
    private static let encoded = ""

    static var value: String? {
        guard !encoded.isEmpty,
              let data = Data(base64Encoded: encoded),
              let key = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !key.isEmpty else { return nil }
        return key
    }
}
