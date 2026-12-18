import SwiftUI

/// The time span a sewing goal covers.
enum GoalPeriod: String, CaseIterable, Identifiable {
    case week, month, quarter, year
    var id: String { rawValue }

    var title: String {
        switch self {
        case .week: return "Nedēļa"
        case .month: return "Mēnesis"
        case .quarter: return "3 mēneši"
        case .year: return "Gads"
        }
    }
    /// "4 tērpi mēnesī"
    var locative: String {
        switch self {
        case .week: return "nedēļā"
        case .month: return "mēnesī"
        case .quarter: return "3 mēnešos"
        case .year: return "gadā"
        }
    }
    var perYear: Int {
        switch self {
        case .week: return 52
        case .month: return 12
        case .quarter: return 4
        case .year: return 1
        }
    }

    /// The calendar week, month, quarter or year that contains `date`.
    func interval(containing date: Date) -> DateInterval {
        let cal = LV.calendar
        let fallback = DateInterval(start: cal.startOfDay(for: date), duration: 86_400)
        switch self {
        case .week: return cal.dateInterval(of: .weekOfYear, for: date) ?? fallback
        case .month: return cal.dateInterval(of: .month, for: date) ?? fallback
        case .year: return cal.dateInterval(of: .year, for: date) ?? fallback
        case .quarter:
            var parts = cal.dateComponents([.year, .month], from: date)
            parts.month = ((parts.month ?? 1) - 1) / 3 * 3 + 1
            guard let start = cal.date(from: parts),
                  let end = cal.date(byAdding: .month, value: 3, to: start) else { return fallback }
            return DateInterval(start: start, end: end)
        }
    }

    /// Heading for the current period, e.g. "Decembris" or "Oktobris – Decembris".
    func heading(for date: Date) -> String {
        let cal = LV.calendar
        let month = cal.component(.month, from: date) - 1
        switch self {
        case .week: return "Šī nedēļa"
        case .month: return LV.monthNames[month]
        case .quarter:
            let first = month / 3 * 3
            return "\(LV.monthNames[first]) – \(LV.monthNames[first + 2].lowercased())"
        case .year: return "\(String(cal.component(.year, from: date))). gads"
        }
    }
}

enum Goal {
    // The old key is kept so a goal that is already set survives the update.
    static let countKey = "monthlyGoal"
    static let periodKey = "goalPeriod"

    /// 1 tērps, 2 tērpi, 11 tērpi, 21 tērps
    static func garments(_ n: Int) -> String {
        n % 10 == 1 && n % 100 != 11 ? "tērps" : "tērpi"
    }
}

/// Count and period controls, shared by the settings screen and the home card.
struct GoalFields: View {
    @AppStorage(Goal.countKey) private var count = 4
    @AppStorage(Goal.periodKey) private var period = GoalPeriod.month

    var body: some View {
        Picker("Laika posms", selection: $period) {
            ForEach(GoalPeriod.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        Stepper("\(count) \(Goal.garments(count)) \(period.locative)", value: $count, in: 1...60)
    }
}

struct GoalSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    GoalFields()
                } footer: {
                    Text("Izvēlies, cik tērpus gribi uzšūt un kādā laika posmā.")
                }
            }
            .navigationTitle("Mans mērķis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Gatavs") { dismiss() } }
            }
        }
        .presentationDetents([.medium])
    }
}
