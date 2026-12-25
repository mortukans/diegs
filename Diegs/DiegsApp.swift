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
        // Every change is saved with keep(), which also explains why there is no autosave.
        .modelContainer(for: [Garment.self, Fabric.self, SewLog.self, JournalEntry.self, SavedIdea.self], isAutosaveEnabled: false)
    }
}

enum AppTab: Hashable { case home, calendar, wardrobe, ideas, journal }

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context
    @ObservedObject private var saving = SaveStatus.shared
    @State private var tab: AppTab = .home
    /// Refreshed at midnight and on every return to the app, so "today" and the goal period stay right.
    @State private var now = Date()

    var body: some View {
        VStack(spacing: 0) {
            if saving.failed { notSaved }
            tabs
        }
        .background(Theme.ground)
        .onAppear { Garment.linkOldGarments(context: context) }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            now = Date()
            if saving.failed { context.keep() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in
            now = Date()
        }
    }

    private var tabs: some View {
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
    }

    private var notSaved: some View {
        VStack(spacing: 8) {
            ErrorBanner(message: "Pēdējās izmaiņas vēl nav saglabātas. Atbrīvo vietu telefonā un neaizver aplikāciju.")
            Button { context.keep() } label: {
                Text("Saglabāt vēlreiz").font(.subheadline.weight(.bold)).frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .padding(.horizontal, 20)
    }
}
