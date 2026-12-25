import XCTest
@testable import Diegs

final class AIAnswerTests: XCTestCase {
    private func response(_ text: String, stop: String = "end_turn") -> Data {
        try! JSONSerialization.data(withJSONObject: [
            "stop_reason": stop,
            "content": [["type": "thinking", "thinking": ""], ["type": "text", "text": text]]
        ])
    }

    private func failure(_ message: String, code: String? = nil) -> Data {
        var error: [String: Any] = ["type": "x", "message": message]
        if let code { error["details"] = ["error_code": code] }
        return try! JSONSerialization.data(withJSONObject: ["type": "error", "error": error])
    }

    private func message(_ data: Data, _ status: Int, own: Bool = true) -> String {
        do {
            _ = try ClaudeClient.answer(from: data, status: status, ownKey: own)
            return "no error"
        } catch { return error.localizedDescription }
    }

    func testAnswerTextIsTakenOut() throws {
        let data = try ClaudeClient.answer(from: response(#"{"ok":true}"#), status: 200, ownKey: true)
        XCTAssertEqual(String(decoding: data, as: UTF8.self), #"{"ok":true}"#)
    }

    func testAnswerFromAModelThatTookOver() throws {
        func body(_ before: String, _ after: String) -> Data {
            try! JSONSerialization.data(withJSONObject: ["stop_reason": "end_turn", "content": [
                ["type": "text", "text": before], ["type": "fallback"], ["type": "text", "text": after]]])
        }
        let joined = try ClaudeClient.answer(from: body(#"{"a":"#, "1}"), status: 200, ownKey: true)
        XCTAssertEqual(String(decoding: joined, as: UTF8.self), #"{"a":1}"#)
        let restarted = try ClaudeClient.answer(from: body(#"{"a":"#, #"{"a":2}"#), status: 200, ownKey: true)
        XCTAssertEqual(String(decoding: restarted, as: UTF8.self), #"{"a":2}"#)
    }

    func testUnexpectedAnswersGiveAReadableError() {
        let unreadable = "Neizdevās nolasīt AI atbildi. Pamēģini vēlreiz."
        XCTAssertEqual(message(response("Protams! Lūk idejas"), 200), unreadable)
        XCTAssertEqual(message(response(""), 200), unreadable)
        XCTAssertEqual(message(Data(#"{"content":"x"}"#.utf8), 200), unreadable)
        XCTAssertEqual(message(response("{", stop: "max_tokens"), 200), "Atbilde bija par garu. Pamēģini vēlreiz.")
        XCTAssertEqual(message(response("", stop: "refusal"), 200), "AI atteicās atbildēt uz šo pieprasījumu.")
        XCTAssertEqual(message(Data("<html>".utf8), 502), "Claude šobrīd ir pārslogots. Pamēģini pēc brīža.")
        XCTAssertEqual(message(Data("<html>".utf8), 200), "Kļūda (200): nezināma kļūda")
    }

    func testWrongAndUsedUpKeys() {
        XCTAssertTrue(message(failure("invalid x-api-key"), 401).hasPrefix("API atslēga nav derīga"))
        XCTAssertTrue(message(failure("invalid x-api-key"), 401, own: false).hasPrefix("Testa versijas AI atslēga"))
        let limits: [(Data, Int)] = [
            (failure("Your credit balance is too low"), 400),
            (failure("You have reached your specified API usage limits."), 400),
            (failure("Billing"), 402),
            (failure("Limit", code: "enforced_spend_limit_reached"), 429)
        ]
        for (data, status) in limits {
            XCTAssertTrue(message(data, status).hasPrefix("Claude kontā beidzies"), "\(status)")
            XCTAssertTrue(message(data, status, own: false).hasPrefix("Testa versijas AI limits"), "\(status)")
        }
        XCTAssertTrue(message(failure("Rate limited"), 429).hasPrefix("Pārāk daudz"))
    }

    func testIdeas() throws {
        func idea(_ title: String) -> String {
            #"{"title":"\#(title)","why":"w","level":"Viegli","time":"t","fabric":"f","uses_stash":true,"photo_query":"q","extra":1}"#
        }
        let many = Data(#"{"ideas":[\#(["", "A", "B", "C", "D"].map(idea).joined(separator: ","))]}"#.utf8)
        XCTAssertEqual(try AIAnswer.ideas(from: many).map(\.title), ["A", "B", "C"])
        for bad in [#"{"ideas":[]}"#, #"{"ideas":[{"title":"A"}]}"#, #"{"idejas":[]}"#, "[]"] {
            XCTAssertThrowsError(try AIAnswer.ideas(from: Data(bad.utf8))) {
                XCTAssertEqual($0.localizedDescription, "Neizdevās nolasīt AI atbildi. Pamēģini vēlreiz.")
            }
        }
    }

    func testSketchRecapAndFabric() throws {
        XCTAssertEqual(try AIAnswer.svg(from: Data(#"{"svg":"```<svg><g/></svg>```"}"#.utf8)), "<svg><g/></svg>")
        XCTAssertThrowsError(try AIAnswer.svg(from: Data(#"{"svg":"<svg><g/>"}"#.utf8)))
        XCTAssertEqual(try AIAnswer.recap(from: Data(#"{"points":[{"label":"Sašūts:","text":"Krekls"}]}"#.utf8)).count, 1)
        XCTAssertThrowsError(try AIAnswer.recap(from: Data(#"{"points":[]}"#.utf8)))
        let fabric = Data(#"{"name":"Lins","kind":"lins","color":"balta","width_cm":9000,"good_for":"krekls"}"#.utf8)
        XCTAssertEqual(try AIAnswer.decode(AIAnswer.Recognition.self, from: fabric).width, 320)
    }

    /// The key is added only in the TestFlight job; the public repo must stay without it.
    func testNoKeyInTheRepo() { XCTAssertNil(BundledKey.value) }
}
