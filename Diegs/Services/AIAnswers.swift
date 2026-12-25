import Foundation

/// The shapes the AI is asked to answer in. Anything else becomes a readable Latvian error, never a crash.
enum AIAnswer {
    static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do { return try JSONDecoder().decode(type, from: data) } catch { throw ClaudeClient.ClaudeError.badResponse }
    }

    struct Recognition: Decodable {
        let name: String
        let kind: String
        let color: String
        let width_cm: Int
        let good_for: String

        /// Kept inside what the width control can show.
        var width: Int { min(320, max(50, width_cm)) }
    }

    struct Ideas: Decodable {
        struct Item: Decodable {
            let title: String
            let why: String
            let level: String
            let time: String
            let fabric: String
            let uses_stash: Bool
            let photo_query: String
        }
        let ideas: [Item]
    }

    /// At most three ideas, without nameless ones. An empty list is an error, so old ideas are not thrown away for it.
    static func ideas(from data: Data) throws -> [Ideas.Item] {
        let items = try decode(Ideas.self, from: data).ideas
            .filter { !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !items.isEmpty else { throw ClaudeClient.ClaudeError.badResponse }
        return Array(items.prefix(3))
    }

    private struct Sketch: Decodable { let svg: String }

    /// The `<svg>…</svg>` part of the answer.
    static func svg(from data: Data) throws -> String {
        let svg = try decode(Sketch.self, from: data).svg
        guard let start = svg.range(of: "<svg"),
              let end = svg.range(of: "</svg>", options: .backwards),
              start.lowerBound < end.lowerBound else { throw ClaudeClient.ClaudeError.badResponse }
        return String(svg[start.lowerBound..<end.upperBound])
    }

    private struct Recap: Decodable { let points: [RecapPoint] }

    /// An empty recap is an error, so it never replaces the last good one.
    static func recap(from data: Data) throws -> [RecapPoint] {
        let points = try decode(Recap.self, from: data).points
        guard !points.isEmpty else { throw ClaudeClient.ClaudeError.badResponse }
        return points
    }
}
