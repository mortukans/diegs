import AVFoundation
import SwiftData
import SwiftUI
import XCTest
@testable import Diegs

/// People's own entries: updates from the versions testers have, a full phone, the app killed while saving.
@MainActor
final class OwnDataTests: XCTestCase {
    private var folder: URL!
    private let env = ProcessInfo.processInfo.environment

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws { opened = []; try? FileManager.default.removeItem(at: folder) }

    /// A context does not keep its container alive, and is unusable without it.
    private var opened: [ModelContainer] = []

    private func open(_ folder: URL) throws -> ModelContainer {
        let container = try ModelContainer(for: Garment.self, Fabric.self, SewLog.self, JournalEntry.self, SavedIdea.self,
                                           configurations: ModelConfiguration(url: folder.appendingPathComponent("diegs.store")))
        opened.append(container)
        return container
    }

    /// What is on disk right now, as after a crash.
    private func snapshot(_ source: URL, _ name: String) throws -> URL {
        let copy = folder.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: copy, withIntermediateDirectories: true)
        for file in try FileManager.default.contentsOfDirectory(atPath: source.path)
        where file.contains("diegs") && !file.hasSuffix("-shm") {
            try FileManager.default.copyItem(at: source.appendingPathComponent(file), to: copy.appendingPathComponent(file))
        }
        return copy
    }

    private func all<T: PersistentModel>(_ type: T.Type, _ context: ModelContext) throws -> [T] {
        try context.fetch(FetchDescriptor<T>())
    }

    private static func photo(_ seed: Int) -> Data { Data((0..<300_000).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ $0 / 256 &+ seed) }) }

    // MARK: Update from an old version

    func testStoresWrittenByBuild14And15() throws {
        guard let stores = env["OLD_STORES"] else { throw XCTSkip("needs the stores that mac-tests.sh writes with the old source") }
        for build in ["14", "15"] {
            let container = try open(try snapshot(URL(fileURLWithPath: stores).appendingPathComponent(build), "from-\(build)"))
            let context = container.mainContext
            Garment.linkOldGarments(context: context)

            let garments = Dictionary(uniqueKeysWithValues: try all(Garment.self, context).map { ($0.name, $0) })
            let fabrics = try context.fetch(FetchDescriptor<Fabric>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)]))
            XCTAssertEqual(garments.keys.sorted(), ["Lina krekls", "Svārki", "Zaļā kleita", "Zīda tops", "Žakete"].sorted())
            XCTAssertEqual(fabrics.filter { $0.name == "Vilna" }.map(\.meters), [2, 4.3])
            XCTAssertEqual(fabrics.filter { $0.name == "Lins" }.map(\.meters), [1.5])
            let newer = try XCTUnwrap(fabrics.first), older = try XCTUnwrap(fabrics.last { $0.name == "Vilna" })
            XCTAssertEqual(older.photo, Self.photo(1))
            XCTAssertEqual(newer.photo, Self.photo(4))
            let jacket = try XCTUnwrap(garments["Žakete"]), skirt = try XCTUnwrap(garments["Svārki"])
            let top = try XCTUnwrap(garments["Zīda tops"]), dress = try XCTUnwrap(garments["Zaļā kleita"])
            XCTAssertEqual(jacket.photo, Self.photo(2))
            XCTAssertEqual(garments["Lina krekls"]?.photo, Self.photo(3))
            XCTAssertEqual(garments.values.filter { $0.finishedAt != nil }.count, 3, "the goal counts the same garments")
            XCTAssertEqual(try all(SewLog.self, context).map(\.title).sorted(), ["Kleita", "Lina krekls", "Svārki", "Žakete"].sorted())
            XCTAssertEqual(try all(JournalEntry.self, context).map { "\($0.text) \($0.durationSec)" }.sorted(),
                           ["Ierunāts teksts 42", "Uzrakstīts teksts 0"])
            let idea = try XCTUnwrap(all(SavedIdea.self, context).first)
            XCTAssertEqual([idea.title, idea.sketchSVG, idea.photoQuery], ["Vilnas svārki", "<svg></svg>", "wool skirt"])
            XCTAssertTrue(idea.isSaved)

            XCTAssertTrue(jacket.fabric(in: fabrics) === older, "build \(build): the newer wool was bought after the jacket was begun")
            XCTAssertTrue(skirt.fabric(in: fabrics) === older, "build \(build): the older wool has the skirt's mark")
            let newSilk = Fabric(name: "Zīds", meters: 9)
            context.insert(newSilk)
            XCTAssertNil(top.fabric(in: [newSilk] + fabrics), "its silk was deleted; a new silk is another fabric")

            jacket.finish(on: Date(), fabric: jacket.fabric(in: fabrics), context: context)
            skirt.reopen(context: context)
            skirt.finish(on: Date(), fabric: skirt.fabric(in: fabrics), context: context)
            dress.reopen(context: context)
            context.keep()
            XCTAssertEqual([newer.meters, older.meters], [2, 3.3])
            XCTAssertEqual(try all(SewLog.self, context).filter { $0.kind == .done }.map(\.title).sorted(),
                           ["Lina krekls", "Svārki", "Žakete"].sorted(), "the renamed dress left the calendar")
            print("NOTE: store of build \(build) checked")
        }
    }

    func testGoalKeysOfOldVersionsAreStillUsed() {
        XCTAssertEqual([Goal.countKey, Goal.periodKey], ["monthlyGoal", "goalPeriod"])
        XCTAssertEqual(GoalPeriod.allCases.map(\.rawValue), ["week", "month", "quarter", "year"])
    }

    // MARK: Calendar and metres

    func testRenamedGarmentIsNotInTheCalendarTwice() throws {
        let container = try open(folder), context = container.mainContext
        let fabric = Fabric(name: "Lins", meters: 3)
        let a = Garment(name: "Kleita", category: .kleita), b = Garment(name: "Krekls", category: .krekls)
        context.insert(fabric); context.insert(a); context.insert(b)
        let noon = Date(timeIntervalSinceReferenceDate: 819_000_000)
        a.use(fabric, meters: 1)
        b.finish(on: noon, fabric: nil, context: context)
        a.finish(on: noon, fabric: fabric, context: context)
        a.name = "Zaļā kleita"
        a.reopen(context: context)
        a.finish(on: noon, fabric: fabric, context: context)
        context.keep()
        XCTAssertEqual(try all(SewLog.self, context).map(\.title).sorted(), ["Krekls", "Zaļā kleita"].sorted())
        XCTAssertEqual(fabric.meters, 2)
        context.delete(a)
        context.keep()
        XCTAssertEqual(fabric.meters, 2)
    }

    // MARK: Photos on disk

    func testPhotoFilesFollowTheirGarments() throws {
        let container = try open(folder), context = container.mainContext
        func files() -> Int {
            let all = FileManager.default.enumerator(atPath: folder.path)?.allObjects as? [String] ?? []
            return all.filter { $0.contains("_EXTERNAL_DATA/") }.count
        }
        let a = Garment(name: "A", category: .kleita), b = Garment(name: "B", category: .kleita)
        a.photo = Self.photo(1); b.photo = Self.photo(1)
        context.insert(a); context.insert(b)
        context.keep()
        print("NOTE: photo files for two garments: \(files())")
        a.photo = Self.photo(2)
        context.keep()
        print("NOTE: after replacing one photo: \(files())")
        XCTAssertLessThanOrEqual(files(), 2, "the replaced photo is gone")
        context.delete(a)
        context.keep()
        let copy = try open(try snapshot(folder, "copy"))
        XCTAssertEqual(try all(Garment.self, copy.mainContext).map(\.photo), [Self.photo(1)], "the same picture in another garment stays")
        context.delete(b)
        context.keep()
        let left = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
        XCTAssertEqual(left.filter { $0.path.contains("_EXTERNAL_DATA/") && !$0.path.contains("/copy/") }.count, 0)
    }

    // MARK: App killed, phone full

    func testKilledWhileSavingLeavesAllOrNothing() throws {
        let container = try open(folder), context = container.mainContext
        context.autosaveEnabled = false
        let fabric = Fabric(name: "Lins", meters: 3), garment = Garment(name: "Krekls", category: .krekls)
        context.insert(fabric); context.insert(garment)
        garment.use(fabric, meters: 1)
        context.keep()
        let before = try Data(contentsOf: folder.appendingPathComponent("diegs.store-wal")).count
        garment.finish(on: Date(), fabric: fabric, context: context)
        context.insert(JournalEntry(text: String(repeating: "Teksts ", count: 3000)))
        context.keep()
        let whole = try Data(contentsOf: folder.appendingPathComponent("diegs.store-wal"))
        XCTAssertGreaterThan(whole.count, before)

        var finished = 0
        for step in 0...8 {
            let copy = try snapshot(folder, "cut-\(step)")
            try whole.prefix(before + (whole.count - before) * step / 8).write(to: copy.appendingPathComponent("diegs.store-wal"))
            let c = try open(copy).mainContext
            let g = try XCTUnwrap(all(Garment.self, c).first), logs = try all(SewLog.self, c).count
            let done = g.finishedAt != nil
            finished += done ? 1 : 0
            XCTAssertEqual(try all(Fabric.self, c).map(\.meters), [done ? 2 : 3], "cut \(step)")
            XCTAssertEqual(logs, done ? 1 : 0, "cut \(step)")
            XCTAssertEqual(g.stashDeducted, done, "cut \(step)")
            XCTAssertEqual(try all(JournalEntry.self, c).count, done ? 1 : 0, "cut \(step)")
        }
        XCTAssertTrue((1...8).contains(finished), "both outcomes were seen: \(finished)")
    }

    func testFullPhoneTellsAndSavesOnceThereIsRoom() throws {
        guard let path = env["SMALL_DISK"] else { throw XCTSkip("needs the tiny disk that mac-tests.sh makes") }
        let disk = URL(fileURLWithPath: path)
        let container = try open(disk), context = container.mainContext
        context.autosaveEnabled = false
        let fabric = Fabric(name: "Lins", meters: 3)
        context.insert(fabric)
        context.keep()
        XCTAssertFalse(SaveStatus.shared.failed)

        let filler = disk.appendingPathComponent("filler")
        FileManager.default.createFile(atPath: filler.path, contents: nil)
        let fd = Darwin.open(filler.path, O_WRONLY)
        for size in [1 << 20, 1 << 16, 4096, 512] {
            let chunk = [UInt8](repeating: 1, count: size)
            while write(fd, chunk, size) == size {}
        }
        fsync(fd); close(fd)

        let garment = Garment(name: "Krekls", category: .krekls)
        garment.photo = Self.photo(7)
        context.insert(garment)
        garment.use(fabric, meters: 1)
        garment.finish(on: Date(), fabric: fabric, context: context)
        context.keep()
        context.keep()
        XCTAssertTrue(context.hasChanges, "nothing was thrown away")
        XCTAssertTrue(SaveStatus.shared.failed, "the user is told")
        XCTAssertEqual(try all(Garment.self, open(try snapshot(disk, "full")).mainContext).count, 0, "the disk really was full")

        try FileManager.default.removeItem(at: filler)
        context.keep()
        XCTAssertFalse(SaveStatus.shared.failed)
        let c = try open(try snapshot(disk, "roomy")).mainContext
        XCTAssertEqual(try all(Garment.self, c).map(\.photo), [Self.photo(7)], "written once, although it was tried twice before")
        XCTAssertEqual(try all(Fabric.self, c).map(\.meters), [2])
        XCTAssertEqual(try all(SewLog.self, c).count, 1)
    }

    // MARK: Late AI answers

    /// The way IdeasView reads its list after waiting for the AI, with an idea deleted meanwhile:
    /// touching a deleted entry would crash the app.
    func testListReadAfterWaitingWhenAnIdeaWasDeleted() async throws {
        let container = try open(folder), context = container.mainContext
        for title in ["A", "B"] {
            context.insert(SavedIdea(title: title, category: .svarki, why: "", level: "", time: "", fabric: "", usesStash: false))
        }
        context.keep()
        let ideas = try all(SavedIdea.self, context)
        var deletedInList: [Bool] = []
        let read = expectation(description: "list read")
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: QueryProbe { deletedInList = $0; read.fulfill() }.modelContainer(container))
        window.isHidden = false
        try await Task.sleep(nanoseconds: 700_000_000)
        context.delete(ideas[0])
        context.keep()
        XCTAssertNil(ideas[0].modelContext, "how a sketch that arrives late knows its idea is gone")
        await fulfillment(of: [read], timeout: 10)
        window.isHidden = true
        XCTAssertEqual(deletedInList, [false], "the list no longer has the deleted idea")
    }

    // MARK: Voice recording

    func testCallDuringRecordingEndsIt() async throws {
        let recorder = SpeechRecorder()
        recorder.isRecording = true
        recorder.transcript = "Šodien piegriezu"
        recorder.seconds = 12
        var saved: [String] = []
        recorder.onFinish = { saved.append("\($0) \($1)") }
        NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: AVAudioSession.sharedInstance(),
                                        userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue])
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertFalse(recorder.isRecording, "it must not look as if it were still listening")
        recorder.stop()
        XCTAssertEqual(saved, ["Šodien piegriezu 12"], "what was said is kept, once")
    }

    func testLeavingTheAppEndsTheRecordingAtOnce() {
        let recorder = SpeechRecorder()
        recorder.isRecording = true
        recorder.transcript = "Šodien piegriezu"
        var saved: [String] = []
        recorder.onFinish = { text, _ in saved.append(text) }
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        XCTAssertFalse(recorder.isRecording)
        XCTAssertEqual(saved, ["Šodien piegriezu"], "saved before iOS can close the app")
    }
}

private struct QueryProbe: View {
    @Query private var ideas: [SavedIdea]
    let report: ([Bool]) -> Void
    var body: some View {
        Text("\(ideas.count)").task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            report(ideas.map { $0.modelContext == nil })
        }
    }
}
