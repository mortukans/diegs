import SwiftData
import UIKit
import XCTest
@testable import Diegs

/// The models exactly as the first TestFlight version (build 11) saved them.
private enum FirstVersion {
    @Model final class Garment {
        var name: String = ""
        var categoryRaw: String = "kleita"
        var statusRaw: String = "inProgress"
        @Attribute(.externalStorage) var photo: Data?
        var createdAt: Date = Date()
        var finishedAt: Date?
        var isCut: Bool = false
        var isSewn: Bool = false
        var fabricNote: String = ""
        var metersUsed: Double = 0
        var stashDeducted: Bool = false
        init(name: String) { self.name = name }
    }
    @Model final class Fabric {
        var name: String = ""
        var kind: String = ""
        var color: String = ""
        var meters: Double = 1
        var widthCm: Int = 150
        var note: String = ""
        var goodFor: String = ""
        @Attribute(.externalStorage) var photo: Data?
        var createdAt: Date = Date()
        init(name: String, meters: Double) { self.name = name; self.meters = meters }
    }
    @Model final class SewLog {
        var date: Date = Date()
        var kindRaw: String = "sewn"
        var title: String = ""
        var note: String = ""
        init(title: String) { self.title = title }
    }
    @Model final class JournalEntry {
        var date: Date = Date()
        var text: String = ""
        var durationSec: Int = 0
        init(text: String) { self.text = text }
    }
    @Model final class SavedIdea {
        var title: String = ""
        var categoryRaw: String = "kleita"
        var why: String = ""
        var level: String = ""
        var time: String = ""
        var fabric: String = ""
        var usesStash: Bool = false
        var isSaved: Bool = false
        var isPlanned: Bool = false
        var createdAt: Date = Date()
        init(title: String) { self.title = title }
    }
}

@MainActor
final class SavingTests: XCTestCase {
    private var folder: URL!
    private var store: URL { folder.appendingPathComponent("diegs.store") }

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: folder) }

    private func open() throws -> ModelContainer {
        try ModelContainer(for: Garment.self, Fabric.self, SewLog.self, JournalEntry.self, SavedIdea.self,
                           configurations: ModelConfiguration(url: store))
    }

    func testDataFromTheFirstVersionSurvivesTheUpdate() throws {
        let photo = Data((0..<400_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        try autoreleasepool {
            let old = try ModelContainer(for: FirstVersion.Garment.self, FirstVersion.Fabric.self, FirstVersion.SewLog.self,
                                         FirstVersion.JournalEntry.self, FirstVersion.SavedIdea.self,
                                         configurations: ModelConfiguration(url: store))
            let garment = FirstVersion.Garment(name: "Lina krekls")
            garment.photo = photo
            garment.fabricNote = "Lins"
            garment.metersUsed = 1.5
            old.mainContext.insert(garment)
            old.mainContext.insert(FirstVersion.Fabric(name: "Lins", meters: 3))
            old.mainContext.insert(FirstVersion.SewLog(title: "Griezu"))
            old.mainContext.insert(FirstVersion.JournalEntry(text: "Gāja labi"))
            old.mainContext.insert(FirstVersion.SavedIdea(title: "Svārki"))
            try old.mainContext.save()
        }
        let new = try open()
        let context = new.mainContext
        let garment = try XCTUnwrap(context.fetch(FetchDescriptor<Garment>()).first)
        let fabrics = try context.fetch(FetchDescriptor<Fabric>())
        XCTAssertEqual(garment.name, "Lina krekls")
        XCTAssertEqual(garment.photo, photo)
        XCTAssertTrue(garment.fabric(in: fabrics) === fabrics.first, "old garments find their fabric by name")
        XCTAssertEqual(try context.fetch(FetchDescriptor<SewLog>()).map(\.title), ["Griezu"])
        XCTAssertEqual(try context.fetch(FetchDescriptor<JournalEntry>()).map(\.text), ["Gāja labi"])
        XCTAssertEqual(try context.fetch(FetchDescriptor<SavedIdea>()).map(\.title), ["Svārki"])

        garment.finish(on: Date(), fabric: garment.fabric(in: fabrics), context: context)
        XCTAssertEqual(fabrics[0].meters, 1.5)
    }

    func testKeepWritesToDiskAtOnce() throws {
        let first = try open()
        first.mainContext.autosaveEnabled = false
        first.mainContext.insert(JournalEntry(text: "Pirmais"))
        first.mainContext.keep()
        let second = try open()
        XCTAssertEqual(try second.mainContext.fetch(FetchDescriptor<JournalEntry>()).map(\.text), ["Pirmais"])
    }

    func testFinishingTwiceTakesMetresAndLogsOnce() throws {
        let container = try open(), context = container.mainContext
        let fabric = Fabric(name: "Vilna", meters: 2)
        let garment = Garment(name: "Svārki", category: .svarki)
        context.insert(fabric); context.insert(garment)
        garment.use(fabric, meters: 0.7)
        garment.finish(on: Date(), fabric: fabric, context: context)
        garment.finish(on: Date(), fabric: fabric, context: context)
        XCTAssertEqual(fabric.meters, 1.3)
        XCTAssertEqual(try context.fetch(FetchDescriptor<SewLog>()).count, 1)
    }

    func testReopeningTakesTheDoneMarkOffTheCalendar() throws {
        let container = try open(), context = container.mainContext
        let noon = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let a = Garment(name: "A", category: .kleita), b = Garment(name: "B", category: .kleita)
        context.insert(a); context.insert(b)
        a.finish(on: noon, fabric: nil, context: context)
        b.finish(on: noon, fabric: nil, context: context)
        a.reopen(context: context)
        context.keep()
        XCTAssertEqual(a.status, .inProgress)
        XCTAssertNil(a.finishedAt)
        XCTAssertEqual(try context.fetch(FetchDescriptor<SewLog>()).map(\.title), ["B"])
    }

    func testFabricsWithTheSameNameAreNotMixedUpAndRenamingKeepsTheLink() throws {
        let container = try open(), context = container.mainContext
        let older = Fabric(name: "Vilna", meters: 5), newer = Fabric(name: "Vilna", meters: 2)
        older.createdAt = Date(timeIntervalSinceNow: -1000)
        let garment = Garment(name: "Žakete", category: .zakete)
        context.insert(older); context.insert(newer); context.insert(garment)
        garment.use(older, meters: 1)
        context.keep()
        XCTAssertTrue(garment.fabric(in: [newer, older]) === older)

        older.rename(to: "Zaļa vilna", context: context)
        XCTAssertEqual(garment.fabricNote, "Zaļa vilna")
        XCTAssertTrue(garment.fabric(in: [newer, older]) === older)
        XCTAssertNil(garment.fabric(in: [newer]), "a deleted fabric is not swapped for its namesake")
    }

    func testRenamingKeepsTheLinkOfGarmentsSavedByOlderVersions() throws {
        let container = try open(), context = container.mainContext
        let fabric = Fabric(name: "Lins", meters: 5)
        let garment = Garment(name: "Krekls", category: .krekls)
        garment.fabricNote = "Lins"
        context.insert(fabric); context.insert(garment)
        context.keep()
        fabric.rename(to: "Balts lins", context: context)
        XCTAssertTrue(garment.fabric(in: [fabric]) === fabric)
        XCTAssertEqual(garment.fabricNote, "Balts lins")
    }

    func testPhotosAreStoredSmall() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let big = UIGraphicsImageRenderer(size: CGSize(width: 3000, height: 4000), format: format).image { c in
            for i in 0..<400 {
                UIColor(hue: CGFloat(i % 37) / 37, saturation: 0.7, brightness: 0.8, alpha: 1).setFill()
                c.fill(CGRect(x: (i * 731) % 3000, y: (i * 977) % 4000, width: 400, height: 300))
            }
        }
        let data = try XCTUnwrap(ImageUtil.jpeg(big))
        XCTAssertEqual(UIImage(data: data)?.size, CGSize(width: 1200, height: 1600))
        XCTAssertLessThan(data.count, 1_500_000)
        XCTAssertEqual(ImageUtil.thumbnail(data, maxSide: 800)?.size, CGSize(width: 600, height: 800))
        XCTAssertNil(ImageUtil.thumbnail(Data("nav bilde".utf8), maxSide: 800))
    }
}
