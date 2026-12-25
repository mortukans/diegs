import SwiftData
import XCTest
@testable import Diegs

/// Compiled by mac-tests.sh against the source of an OLD build, never against the current one.
/// Saves the kind of data its testers have; OwnDataTests opens the result with the current version.
@MainActor
final class WriteStoreTests: XCTestCase {
    func testWriteStore() throws {
        let folder = URL(fileURLWithPath: try XCTUnwrap(ProcessInfo.processInfo.environment["OUT_DIR"]))
        let container = try ModelContainer(for: Garment.self, Fabric.self, SewLog.self, JournalEntry.self, SavedIdea.self,
                                           configurations: ModelConfiguration(url: folder.appendingPathComponent("diegs.store")))
        let context = container.mainContext
        let start = Date(timeIntervalSinceReferenceDate: 819_000_000), day = 86_400.0

        func fabric(_ name: String, _ meters: Double, _ at: Double, photo: Int? = nil) -> Fabric {
            let f = Fabric(name: name, kind: "Vilna", meters: meters)
            f.createdAt = start + at * day
            f.photo = photo.map(Self.photo)
            context.insert(f)
            return f
        }
        // As the old editor saved it: only the name of the fabric is kept.
        func garment(_ name: String, _ at: Double, _ fabric: Fabric?, _ meters: Double, photo: Int? = nil) -> Garment {
            let g = Garment(name: name, category: .kleita)
            g.createdAt = start + at * day
            g.fabricNote = fabric?.name ?? ""
            g.metersUsed = fabric == nil ? 0 : meters
            g.photo = photo.map(Self.photo)
            context.insert(g)
            return g
        }

        let olderWool = fabric("Vilna", 5, 0, photo: 1)
        let linen = fabric("Lins", 3, 0)
        let silk = fabric("Zīds", 2, 0)
        _ = garment("Žakete", 1, olderWool, 1, photo: 2)
        let shirt = garment("Lina krekls", 1, linen, 1.5, photo: 3)
        shirt.finish(on: start + 2 * day, fabric: linen, context: context)
        _ = garment("Zīda tops", 1, silk, 1)
        context.delete(silk)
        let dress = garment("Kleita", 1, nil, 0)
        dress.finish(on: start + 3 * day, fabric: nil, context: context)
        dress.name = "Zaļā kleita"
        _ = fabric("Vilna", 2, 4, photo: 4)
        // Made from the older wool, picked by hand although a newer namesake exists.
        let skirt = garment("Svārki", 5, olderWool, 0.7)
        skirt.finish(on: start + 5 * day, fabric: olderWool, context: context)

        context.insert(SewLog(date: start + day, kind: .sewn, title: "Žakete", note: "40 min"))
        context.insert(JournalEntry(date: start, text: "Ierunāts teksts", durationSec: 42))
        context.insert(JournalEntry(date: start + day, text: "Uzrakstīts teksts"))
        let idea = SavedIdea(title: "Vilnas svārki", category: .svarki, why: "Der", level: "Viegli", time: "3 st", fabric: "Vilna", usesStash: true)
        idea.isSaved = true
        idea.sketchSVG = "<svg></svg>"
        idea.photoQuery = "wool skirt"
        context.insert(idea)
        try context.save()
    }

    static func photo(_ seed: Int) -> Data { Data((0..<300_000).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ $0 / 256 &+ seed) }) }
}
