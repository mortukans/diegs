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
    @State private var tab: AppTab = .home

    var body: some View {
        TabView(selection: $tab) {
            HomeView(tab: $tab)
                .tabItem { Label("Sākums", systemImage: "house") }
                .tag(AppTab.home)
            CalendarView()
                .tabItem { Label("Kalendārs", systemImage: "calendar") }
                .tag(AppTab.calendar)
            WardrobeView()
                .tabItem { Label("Skapis", systemImage: "hanger") }
                .tag(AppTab.wardrobe)
            IdeasView()
                .tabItem { Label("Idejas", systemImage: "sparkles") }
                .tag(AppTab.ideas)
            JournalView()
                .tabItem { Label("Žurnāls", systemImage: "mic") }
                .tag(AppTab.journal)
        }
    }
}
