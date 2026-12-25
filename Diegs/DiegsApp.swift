import SwiftUI
import SwiftData

@main
struct DiegsApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(Theme.thread)
                .preferredColorScheme(.light)
        }
        .modelContainer(for: [Garment.self, Fabric.self, SewLog.self, JournalEntry.self, SavedIdea.self])
    }
}

enum AppTab: Hashable { case home, calendar, wardrobe, ideas, journal }

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab: AppTab = .home
    /// Refreshed at midnight and on every return to the app, so "today" and the goal period stay right.
    @State private var now = Date()

    var body: some View {
        TabView(selection: $tab) {
            HomeView(tab: $tab, now: now)
                .tabItem { Label("Sākums", systemImage: "house") }
                .tag(AppTab.home)
            CalendarView(now: now)
                .tabItem { Label("Kalendārs", systemImage: "calendar") }
                .tag(AppTab.calendar)
            WardrobeView(now: now)
                .tabItem { Label("Skapis", systemImage: "hanger") }
                .tag(AppTab.wardrobe)
            IdeasView()
                .tabItem { Label("Idejas", systemImage: "sparkles") }
                .tag(AppTab.ideas)
            JournalView()
                .tabItem { Label("Žurnāls", systemImage: "mic") }
                .tag(AppTab.journal)
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { now = Date() } }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in
            now = Date()
        }
    }
}
