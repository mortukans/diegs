import SwiftData
import SwiftUI
import XCTest
@testable import Diegs

private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
    LV.calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
}

final class DateTests: XCTestCase {
    func testLatvianDaysOverNewYear() {
        XCTAssertEqual(LV.day(date(2026, 12, 25), "EEEEdMMMM", now: date(2026, 12, 31)), "Piektdiena, 25. decembris")
        let lastYear = LV.day(date(2026, 12, 31), "EEEEdMMMM", now: date(2027, 1, 1))
        XCTAssertTrue(lastYear.contains("2026"), lastYear)
        XCTAssertTrue(lastYear.contains("31. decembris"), lastYear)
    }

    func testGoalPeriodsOverNewYear() {
        let eve = date(2026, 12, 31, 23), day = date(2027, 1, 1, 0)
        for period in [GoalPeriod.month, .quarter, .year] {
            XCTAssertEqual(period.interval(containing: eve).end, day, period.rawValue)
            XCTAssertEqual(period.interval(containing: day).start, day, period.rawValue)
        }
        // 31 December 2026 is a Thursday: both days are in the week from Monday the 28th.
        XCTAssertEqual(GoalPeriod.week.interval(containing: eve), GoalPeriod.week.interval(containing: day))
        XCTAssertEqual(GoalPeriod.week.interval(containing: day).start, date(2026, 12, 28, 0))
        XCTAssertEqual(GoalPeriod.month.heading(for: day), "Janvāris")
        XCTAssertEqual(GoalPeriod.quarter.heading(for: eve), "Oktobris – decembris")
    }

    func testPlurals() {
        XCTAssertEqual([1, 2, 11, 21].map(Goal.garments), ["tērps", "tērpi", "tērpi", "tērps"])
    }
}

/// Draws the main screens with demo data on a small and a large iPhone, in normal and large text.
@MainActor
final class ScreenTests: XCTestCase {
    func testScreens() throws {
        let container = try ModelContainer(for: Garment.self, Fabric.self, SewLog.self, JournalEntry.self, SavedIdea.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let now = date(2027, 1, 1)
        let garment = fill(container.mainContext, now: now)
        let fabric = try XCTUnwrap(container.mainContext.fetch(FetchDescriptor<Fabric>()).first)

        let screens: [(String, AnyView)] = [
            ("home", AnyView(HomeView(tab: .constant(.home), now: now))),
            ("calendar", AnyView(CalendarView(now: now))),
            ("wardrobe", AnyView(WardrobeView(now: now))),
            ("ideas", AnyView(IdeasView())),
            ("journal", AnyView(JournalView())),
            ("log", AnyView(LogEditor(date: now, kind: .done))),
            ("garment", AnyView(GarmentEditor(garment: garment))),
            ("fabric", AnyView(FabricEditor(fabric: fabric))),
            ("settings", AnyView(SettingsView()))
        ]
        let small = CGSize(width: 375, height: 1000), large = CGSize(width: 440, height: 1000)
        for (name, view) in screens {
            try shoot(view, container, small, .large, false, "\(name)-small")
            try shoot(view, container, large, .large, true, "\(name)-large-dark")
            try shoot(view, container, small, .accessibility2, false, "\(name)-small-bigtext")
        }
        SaveStatus.shared.failed = true
        defer { SaveStatus.shared.failed = false }
        try shoot(AnyView(RootView()), container, small, .large, false, "phone-full-small")
    }

    private func fill(_ context: ModelContext, now: Date) -> Garment {
        func photo(_ color: UIColor) -> Data? {
            ImageUtil.jpeg(UIGraphicsImageRenderer(size: CGSize(width: 900, height: 1600)).image { c in
                color.setFill()
                c.fill(CGRect(x: 0, y: 0, width: 900, height: 1600))
                UIColor.white.setStroke()
                c.cgContext.setLineWidth(20)
                c.cgContext.strokeEllipse(in: CGRect(x: 50, y: 400, width: 800, height: 800))
            })
        }
        let fabric = Fabric(name: "Pelēka vilna ar smalkām rūtiņām", kind: "Vilna", meters: 2.4)
        fabric.goodFor = "svārki, žakete"
        fabric.photo = photo(.gray)
        context.insert(fabric)
        let open = Garment(name: "Ziemas žakete ar oderi", category: .zakete)
        open.isCut = true
        open.photo = photo(.brown)
        open.use(fabric, meters: 1.8)
        context.insert(open)
        for (name, day) in [("Lina krekls", date(2026, 12, 30)), ("Jaungada kleita", now)] {
            let done = Garment(name: name, category: .kleita)
            done.photo = photo(.systemTeal)
            context.insert(done)
            done.finish(on: day, fabric: nil, context: context)
        }
        context.insert(SewLog(date: now, kind: .sewn, title: "Ziemas žakete ar oderi", note: "Iešuvu kabatas, 40 min"))
        context.insert(SewLog(date: now, kind: .found, title: "Pogas"))
        context.insert(JournalEntry(date: date(2026, 12, 31), text: "Rāvējslēdzējs beidzot sanāca taisns."))
        let idea = SavedIdea(title: "Vilnas A līnijas svārki", category: .svarki, why: "Der pie žaketes un izmanto pelēko vilnu.",
                             level: "Vidēji", time: "~5 st · 2 vakari", fabric: "No krājumiem: Pelēka vilna 1,5 m", usesStash: true)
        idea.isSaved = true
        context.insert(idea)
        context.keep()
        return open
    }

    private func shoot(_ view: AnyView, _ container: ModelContainer, _ size: CGSize, _ text: DynamicTypeSize,
                       _ dark: Bool, _ name: String) throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        window.overrideUserInterfaceStyle = dark ? .dark : .light
        window.rootViewController = UIHostingController(rootView: view
            .modelContainer(container)
            .tint(Theme.thread)
            .preferredColorScheme(.light)
            .dynamicTypeSize(text))
        window.isHidden = false
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.8))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        window.isHidden = true
        let data = try XCTUnwrap(image.jpegData(compressionQuality: 0.8))
        XCTAssertGreaterThan(data.count, 8_000, "\(name) looks empty")
        if let folder = ProcessInfo.processInfo.environment["SHOTS_DIR"] {
            try data.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).jpg"))
        }
    }
}
