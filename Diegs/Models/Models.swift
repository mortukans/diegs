import Foundation
import SwiftData

/// True while the latest changes could not be written to disk, usually because the phone is full.
final class SaveStatus: ObservableObject {
    static let shared = SaveStatus()
    @Published var failed = false
}

extension ModelContext {
    /// Writes to disk now instead of waiting for autosave, so nothing is lost if the app is closed right after.
    /// After a failure the changes stay in the context, the user is told, and the next call tries them again.
    @discardableResult
    func keep() -> Bool {
        var failed = false
        if hasChanges {
            // SwiftData must not even try on a full phone: after a failed save, the next good one
            // writes every new entry twice. For the same reason autosave is off (DiegsApp).
            if hasRoom {
                do { try save() } catch {
                    print("Saving failed: \(error)")
                    failed = true
                }
            } else {
                failed = true
            }
        }
        if SaveStatus.shared.failed != failed { SaveStatus.shared.failed = failed }
        return !failed
    }

    /// A photo takes up to about 1.5 MB; the rest is a margin for the database's own files.
    private var hasRoom: Bool {
        guard let store = container.configurations.first, !store.isStoredInMemoryOnly else { return true }
        let folder = URL(fileURLWithPath: store.url.deletingLastPathComponent().path)
        guard let free = try? folder.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity else { return true }
        return free > 20_000_000
    }
}

enum GarmentCategory: String, CaseIterable, Identifiable, Codable {
    case kleita, bikses, svarki, krekls, dzemperis, zakete, cits
    var id: String { rawValue }
    var title: String {
        switch self {
        case .kleita: return "Kleita"
        case .bikses: return "Bikses"
        case .svarki: return "Svārki"
        case .krekls: return "Krekls"
        case .dzemperis: return "Džemperis"
        case .zakete: return "Žakete"
        case .cits: return "Cits"
        }
    }
    var plural: String {
        switch self {
        case .kleita: return "Kleitas"
        case .bikses: return "Bikses"
        case .svarki: return "Svārki"
        case .krekls: return "Krekli"
        case .dzemperis: return "Džemperi"
        case .zakete: return "Žaketes"
        case .cits: return "Citi"
        }
    }
    var symbol: String {
        switch self {
        case .kleita: return "figure.dress.line.vertical.figure"
        case .bikses: return "figure.walk"
        case .svarki: return "triangle"
        case .krekls: return "tshirt"
        case .dzemperis: return "tshirt.fill"
        case .zakete: return "hanger"
        case .cits: return "scissors"
        }
    }
}

enum GarmentStatus: String, CaseIterable, Identifiable, Codable {
    case inProgress, done, altered
    var id: String { rawValue }
    var title: String {
        switch self {
        case .inProgress: return "Procesā"
        case .done: return "Pašas šūts"
        case .altered: return "Pārveidots"
        }
    }
}

enum LogKind: String, CaseIterable, Identifiable, Codable {
    case sewn, found, done
    var id: String { rawValue }
    var title: String {
        switch self {
        case .sewn: return "Šuvu"
        case .found: return "Atradu"
        case .done: return "Gatavs"
        }
    }
}

@Model
final class Garment {
    var name: String = ""
    var categoryRaw: String = GarmentCategory.kleita.rawValue
    var statusRaw: String = GarmentStatus.inProgress.rawValue
    @Attribute(.externalStorage) var photo: Data?
    var createdAt: Date = Date()
    var finishedAt: Date?
    var isCut: Bool = false
    var isSewn: Bool = false
    var fabricNote: String = ""
    /// `createdAt` of the chosen fabric: two fabrics may share a name. Nil in garments saved before build 16.
    var fabricCreatedAt: Date?
    var metersUsed: Double = 0
    /// True once `metersUsed` has been taken off the fabric stash, so it never happens twice.
    var stashDeducted: Bool = false

    init(name: String, category: GarmentCategory, status: GarmentStatus = .inProgress) {
        self.name = name
        self.categoryRaw = category.rawValue
        self.statusRaw = status.rawValue
    }

    var category: GarmentCategory {
        get { GarmentCategory(rawValue: categoryRaw) ?? .cits }
        set { categoryRaw = newValue.rawValue }
    }
    var status: GarmentStatus {
        get { GarmentStatus(rawValue: statusRaw) ?? .inProgress }
        set { statusRaw = newValue.rawValue }
    }
    var progress: Double {
        if status != .inProgress { return 1 }
        return (isCut ? 0.3 : 0) + (isSewn ? 0.4 : 0)
    }

    /// The stash fabric this garment is made from.
    func fabric(in fabrics: [Fabric]) -> Fabric? {
        if let fabricCreatedAt { return fabrics.first { $0.createdAt == fabricCreatedAt } }
        return fabricNote.isEmpty ? nil : fabrics.first { $0.name == fabricNote }
    }

    /// Garments saved before build 16 know their fabric only by name. This settles which one is meant, once,
    /// so that a namesake bought later never takes its place. A fabric that is gone stays gone.
    static func linkOldGarments(context: ModelContext) {
        let old = ((try? context.fetch(FetchDescriptor<Garment>())) ?? []).filter { $0.fabricCreatedAt == nil && !$0.fabricNote.isEmpty }
        guard !old.isEmpty,
              let fabrics = try? context.fetch(FetchDescriptor<Fabric>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])) else { return }
        for garment in old {
            let namesakes = fabrics.filter { $0.name == garment.fabricNote }
            let marked = garment.stashDeducted ? namesakes.first { $0.note == garment.stashMark } : nil
            let fabric = marked ?? namesakes.first { $0.createdAt <= garment.createdAt } ?? namesakes.first
            garment.fabricCreatedAt = fabric?.createdAt ?? .distantPast
        }
        context.keep()
    }

    /// The note a fabric gets when this garment takes its metres.
    private var stashMark: String { "−\(metersUsed.meters) m: \(name)" }

    func use(_ fabric: Fabric?, meters: Double) {
        fabricNote = fabric?.name ?? ""
        fabricCreatedAt = fabric?.createdAt
        metersUsed = fabric == nil ? 0 : meters
    }

    /// Puts a finished garment back on the table and takes its "Gatavs" mark off the calendar.
    func reopen(context: ModelContext) {
        if let finishedAt {
            let marks = ((try? context.fetch(FetchDescriptor<SewLog>())) ?? []).filter { $0.kind == .done && $0.date == finishedAt }
            // If the garment was renamed since, its mark is the one that no other garment of that moment owns.
            let others = ((try? context.fetch(FetchDescriptor<Garment>())) ?? []).filter { $0 !== self && $0.finishedAt == finishedAt }
            if let mark = marks.first(where: { $0.title == name })
                ?? marks.first(where: { mark in !others.contains { $0.name == mark.title } }) {
                context.delete(mark)
            }
        }
        finishedAt = nil
        status = .inProgress
    }

    /// Marks the garment finished, logs it once, and takes the used metres off `fabric` once.
    func finish(on date: Date, as newStatus: GarmentStatus = .done, fabric: Fabric?, context: ModelContext) {
        status = newStatus
        if finishedAt == nil {
            finishedAt = date
            context.insert(SewLog(date: date, kind: .done, title: name, note: "Gatavs! Pievienots skapim"))
        }
        if !stashDeducted, let fabric, metersUsed > 0 {
            fabric.meters = max(0, ((fabric.meters - metersUsed) * 10).rounded() / 10)
            fabric.note = stashMark
            stashDeducted = true
        }
    }
}

@Model
final class Fabric {
    var name: String = ""
    var kind: String = ""
    var color: String = ""
    var meters: Double = 1
    var widthCm: Int = 150
    var note: String = ""
    var goodFor: String = ""
    @Attribute(.externalStorage) var photo: Data?
    var createdAt: Date = Date()

    init(name: String, kind: String = "", meters: Double = 1) {
        self.name = name
        self.kind = kind
        self.meters = meters
    }

    /// Renames the fabric in the garments made from it too, so they don't lose it.
    func rename(to newName: String, context: ModelContext) {
        guard newName != name else { return }
        let newestFirst = SortDescriptor(\Fabric.createdAt, order: .reverse)
        let fabrics = (try? context.fetch(FetchDescriptor(sortBy: [newestFirst]))) ?? []
        for garment in (try? context.fetch(FetchDescriptor<Garment>())) ?? [] where garment.fabric(in: fabrics) === self {
            garment.fabricNote = newName
            garment.fabricCreatedAt = createdAt
        }
        name = newName
    }
}

@Model
final class SewLog {
    var date: Date = Date()
    var kindRaw: String = LogKind.sewn.rawValue
    var title: String = ""
    var note: String = ""

    init(date: Date = Date(), kind: LogKind, title: String, note: String = "") {
        self.date = date
        self.kindRaw = kind.rawValue
        self.title = title
        self.note = note
    }

    var kind: LogKind { LogKind(rawValue: kindRaw) ?? .sewn }
}

@Model
final class JournalEntry {
    var date: Date = Date()
    var text: String = ""
    var durationSec: Int = 0

    init(date: Date = Date(), text: String, durationSec: Int = 0) {
        self.date = date
        self.text = text
        self.durationSec = durationSec
    }
}

@Model
final class SavedIdea {
    var title: String = ""
    var categoryRaw: String = GarmentCategory.kleita.rawValue
    var why: String = ""
    var level: String = ""
    var time: String = ""
    var fabric: String = ""
    var usesStash: Bool = false
    var isSaved: Bool = false
    var isPlanned: Bool = false
    var createdAt: Date = Date()
    /// Fashion sketch drawn by the AI, as SVG markup. Empty until it has been drawn.
    var sketchSVG: String = ""
    /// Short English phrase for finding real photos of similar garments.
    var photoQuery: String = ""

    init(title: String, category: GarmentCategory, why: String, level: String, time: String, fabric: String, usesStash: Bool) {
        self.title = title
        self.categoryRaw = category.rawValue
        self.why = why
        self.level = level
        self.time = time
        self.fabric = fabric
        self.usesStash = usesStash
    }

    var category: GarmentCategory { GarmentCategory(rawValue: categoryRaw) ?? .cits }
}
