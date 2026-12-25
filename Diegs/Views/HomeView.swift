import SwiftUI
import SwiftData

struct HomeView: View {
    @Binding var tab: AppTab
    let now: Date
    @Query(sort: \Garment.createdAt, order: .reverse) private var garments: [Garment]
    @Query(sort: \SewLog.date, order: .reverse) private var logs: [SewLog]
    @Query(sort: \SavedIdea.createdAt, order: .reverse) private var ideas: [SavedIdea]
    @AppStorage(Goal.countKey) private var goal = 4
    @AppStorage(Goal.periodKey) private var period = GoalPeriod.month

    @State private var showSettings = false
    @State private var logKind: LogKind?
    @State private var editGarment: Garment?
    @State private var newGarment = false
    @State private var showGoal = false

    private var cal: Calendar { LV.calendar }

    private var doneInPeriod: Int {
        let span = period.interval(containing: now)
        return garments.compactMap(\.finishedAt).filter { $0 >= span.start && $0 < span.end }.count
    }

    private var inProgress: Garment? { garments.first { $0.status == .inProgress } }

    /// Weeks in a row (counting back from this week or last week) with at least one entry.
    private var streak: Int {
        let weeks = Set(logs.compactMap { cal.dateInterval(of: .weekOfYear, for: $0.date)?.start })
        guard var week = cal.dateInterval(of: .weekOfYear, for: now)?.start else { return 0 }
        if !weeks.contains(week) { week = cal.date(byAdding: .weekOfYear, value: -1, to: week) ?? week }
        var count = 0
        while weeks.contains(week) {
            count += 1
            week = cal.date(byAdding: .weekOfYear, value: -1, to: week) ?? week
        }
        return count
    }

    private var daysLeft: Int {
        let end = period.interval(containing: now).end
        return max(0, cal.dateComponents([.day], from: cal.startOfDay(for: now), to: end).day ?? 0)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    goalCard
                    if let g = inProgress { inProgressCard(g) }
                    quickLog
                    ideaTeaser
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .background(Theme.ground)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Iestatījumi")
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showGoal) { GoalSheet() }
            .sheet(item: $logKind) { LogEditor(date: Date(), kind: $0) }
            .sheet(item: $editGarment) { GarmentEditor(garment: $0) }
            .sheet(isPresented: $newGarment) { GarmentEditor(garment: nil) }
        }
    }

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Text(LV.day(now, "EEEEdMMMM", now: now))
                    .font(.subheadline).foregroundStyle(Theme.muted)
                Text(greeting).font(Theme.title(32)).foregroundStyle(Theme.ink)
            }
            Spacer()
            if streak > 0 {
                Label("\(streak) ned.", systemImage: "flame")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Theme.thread)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(.white, in: Capsule())
                    .accessibilityLabel(streak % 10 == 1 && streak % 100 != 11 ? "\(streak) nedēļa pēc kārtas" : "\(streak) nedēļas pēc kārtas")
            }
        }
    }

    private var greeting: String {
        let h = cal.component(.hour, from: now)
        switch h {
        case 5..<12: return "Labrīt!"
        case 12..<18: return "Labdien!"
        default: return "Labvakar!"
        }
    }

    private var goalCard: some View {
        let remaining = max(0, goal - doneInPeriod)
        return Button { showGoal = true } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(period.heading(for: now)) — mērķis")
                            .font(.footnote).foregroundStyle(.white.opacity(0.75))
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\(doneInPeriod)").font(Theme.title(44))
                            Text("/ \(goal) \(Goal.garments(goal))").font(Theme.title(20)).foregroundStyle(.white.opacity(0.75))
                        }
                    }
                    Spacer()
                    Label("Mainīt", systemImage: "slider.horizontal.3")
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(.white.opacity(0.16), in: Capsule())
                }
                if goal <= 12 {
                    HStack(spacing: 6) {
                        ForEach(0..<max(goal, 1), id: \.self) { i in
                            RoundedRectangle(cornerRadius: 5)
                                .fill(i < doneInPeriod ? Theme.coral : Color.white.opacity(0.18))
                                .frame(height: 10)
                        }
                    }
                    .accessibilityHidden(true)
                } else {
                    ProgressView(value: Double(min(doneInPeriod, goal)), total: Double(goal))
                        .tint(Theme.coral)
                        .accessibilityHidden(true)
                }
                Text(remaining == 0
                     ? "Mērķis sasniegts! Viss, ko vēl uzšūsi, ir bonuss."
                     : "Vēl \(remaining) \(Goal.garments(remaining)) · laiks: \(daysLeft) d.")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.9))
            }
            .foregroundStyle(.white)
            .padding(20)
            .background(Theme.ink, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Atver mērķa maiņu")
    }

    private func inProgressCard(_ g: Garment) -> some View {
        Button { editGarment = g } label: {
            HStack(spacing: 14) {
                PhotoTile(data: g.photo, symbol: g.category.symbol, tint: Theme.sageSoft, radius: 16)
                    .frame(width: 72, height: 88)
                VStack(alignment: .leading, spacing: 6) {
                    Text("ŠOBRĪD UZ GALDA").font(.caption.weight(.medium)).foregroundStyle(Theme.muted)
                    Text(g.name).font(.headline).foregroundStyle(Theme.ink)
                    HStack(spacing: 4) {
                        step("Piegriezts", g.isCut)
                        step("Sašūts", g.isSewn)
                        step("Gatavs", false)
                    }
                    ProgressView(value: g.progress).tint(Theme.sage)
                }
                Spacer(minLength: 0)
            }
            .card()
        }
        .buttonStyle(.plain)
    }

    private func step(_ title: String, _ on: Bool) -> some View {
        Text(title)
            .font(.caption2.weight(.medium))
            .lineLimit(1).minimumScaleFactor(0.5)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .foregroundStyle(on ? Theme.sage : Theme.muted)
            .background(on ? Theme.sageSoft : Theme.ground, in: Capsule())
    }

    private var quickLog: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Ko tu šodien izdarīji?").font(.headline).foregroundStyle(Theme.ink)
            HStack(spacing: 8) {
                quickButton("Šuvu", "scissors", Theme.thread) { logKind = .sewn }
                quickButton("Atradu", "magnifyingglass", Theme.blue) { logKind = .found }
                quickButton("Gatavs!", "checkmark", Theme.sage) { logKind = .done }
            }
            Button { newGarment = true } label: {
                Label("Sākt jaunu tērpu", systemImage: "plus")
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(Theme.ink)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line, style: StrokeStyle(lineWidth: 1, dash: [5])))
            }
        }
    }

    private func quickButton(_ title: String, _ symbol: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.title3).foregroundStyle(color)
                Text(title).font(.footnote.weight(.medium)).foregroundStyle(Theme.ink)
            }
            .frame(maxWidth: .infinity, minHeight: 72)
            .background(.white, in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
    }

    private var ideaTeaser: some View {
        let idea = ideas.first(where: { $0.isPlanned }) ?? ideas.first(where: { $0.isSaved })
        return Button { tab = .ideas } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "sparkles").font(.title2).foregroundStyle(Theme.thread)
                VStack(alignment: .leading, spacing: 2) {
                    Text(idea?.isPlanned == true ? "ŠĪS NEDĒĻAS PLĀNS" : "IDEJA TEV")
                        .font(.caption.weight(.bold)).foregroundStyle(Theme.thread)
                    Text(idea.map { "\($0.title) — \($0.why)" } ?? "Paskaties, ko AI iesaka uzšūt no tā, kas tev jau ir skapī un krājumos.")
                        .font(.subheadline).foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.leading)
                        .lineLimit(3)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .background(Theme.threadSoft, in: RoundedRectangle(cornerRadius: 24))
        }
        .buttonStyle(.plain)
    }
}

