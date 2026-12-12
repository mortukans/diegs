import SwiftUI
import SwiftData

struct HomeView: View {
    @Binding var tab: AppTab
    @Query(sort: \Garment.createdAt, order: .reverse) private var garments: [Garment]
    @Query(sort: \SewLog.date, order: .reverse) private var logs: [SewLog]
    @Query(sort: \SavedIdea.createdAt, order: .reverse) private var ideas: [SavedIdea]
    @AppStorage("monthlyGoal") private var goal = 4

    @State private var showSettings = false
    @State private var logKind: LogKind?
    @State private var editGarment: Garment?
    @State private var finishGarment: Garment?
    @State private var newGarment = false
    @State private var newFinished = false

    private var cal: Calendar { LV.calendar }
    private var now: Date { Date() }

    private var doneThisMonth: Int {
        garments.filter { g in
            guard let d = g.finishedAt else { return false }
            return cal.isDate(d, equalTo: now, toGranularity: .month)
        }.count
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
        guard let end = cal.dateInterval(of: .month, for: now)?.end else { return 0 }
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
            .sheet(item: $logKind) { kind in
                LogEditor(date: Date(), kind: kind, title: kind == .sewn ? (inProgress?.name ?? "") : "")
            }
            .sheet(item: $editGarment) { GarmentEditor(garment: $0) }
            .sheet(item: $finishGarment) { GarmentEditor(garment: $0, finishNow: true) }
            .sheet(isPresented: $newGarment) { GarmentEditor(garment: nil, finishNow: newFinished) }
        }
    }

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Text(LV.format(now, "EEEEdMMMM").capitalized)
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
                    .accessibilityLabel("\(streak) nedēļas pēc kārtas")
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
        let monthIndex = cal.component(.month, from: now) - 1
        let remaining = max(0, goal - doneThisMonth)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(LV.monthNames[monthIndex]) — mērķis")
                        .font(.footnote).foregroundStyle(.white.opacity(0.75))
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(doneThisMonth)").font(Theme.title(44))
                        Text("/ \(goal) tērpi").font(Theme.title(20)).foregroundStyle(.white.opacity(0.75))
                    }
                }
                Spacer()
                Text("Viens tērps\nnedēļā").font(.footnote).multilineTextAlignment(.trailing)
                    .foregroundStyle(.white.opacity(0.75))
            }
            HStack(spacing: 6) {
                ForEach(0..<max(goal, 1), id: \.self) { i in
                    RoundedRectangle(cornerRadius: 5)
                        .fill(i < doneThisMonth ? Color(red: 0.94, green: 0.54, blue: 0.43) : Color.white.opacity(0.18))
                        .frame(height: 10)
                }
            }
            .accessibilityHidden(true)
            Text(remaining == 0
                 ? "Mērķis sasniegts! Viss, ko vēl uzšūsi, ir bonuss."
                 : "Vēl \(remaining) līdz \(LV.monthGenitive[monthIndex]) beigām · atlikušas \(daysLeft) dienas.")
                .font(.subheadline).foregroundStyle(.white.opacity(0.9))
        }
        .foregroundStyle(.white)
        .padding(20)
        .background(Theme.ink, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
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
            .padding(.horizontal, 8).padding(.vertical, 3)
            .foregroundStyle(on ? Theme.sage : Theme.muted)
            .background(on ? Theme.sageSoft : Theme.ground, in: Capsule())
    }

    private var quickLog: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Ko tu šodien izdarīji?").font(.headline).foregroundStyle(Theme.ink)
            HStack(spacing: 8) {
                quickButton("Sašuvu", "scissors", Theme.thread) { logKind = .sewn }
                quickButton("Atradu", "magnifyingglass", Theme.blue) { logKind = .found }
                quickButton("Gatavs!", "checkmark", Theme.sage) {
                    if let g = inProgress { finishGarment = g } else { newFinished = true; newGarment = true }
                }
            }
            Button { newFinished = false; newGarment = true } label: {
                Label("Sākt jaunu tērpu", systemImage: "plus")
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity).frame(height: 44)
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

