import SwiftUI
import SwiftData

struct CalendarView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SewLog.date) private var logs: [SewLog]

    let now: Date
    @State private var month: Date
    @State private var selected: Date
    @State private var adding = false

    init(now: Date) {
        self.now = now
        _month = State(initialValue: now)
        _selected = State(initialValue: now)
    }

    private var cal: Calendar { LV.calendar }

    private var monthLogs: [SewLog] {
        logs.filter { cal.isDate($0.date, equalTo: month, toGranularity: .month) }
    }

    private var selectedLogs: [SewLog] {
        logs.filter { cal.isDate($0.date, inSameDayAs: selected) }
    }

    /// nil = empty cell before the 1st of the month
    private var cells: [Date?] {
        guard let interval = cal.dateInterval(of: .month, for: month),
              let days = cal.range(of: .day, in: .month, for: month) else { return [] }
        let first = interval.start
        let weekday = cal.component(.weekday, from: first)
        let offset = (weekday - cal.firstWeekday + 7) % 7
        var result: [Date?] = Array(repeating: nil, count: offset)
        for d in days {
            result.append(cal.date(byAdding: .day, value: d - 1, to: first))
        }
        return result
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    stats
                    grid
                    dayDetail
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .background(Theme.ground)
            .onChange(of: now) { old, new in
                // A new day has begun: follow it, unless another day was picked.
                if !cal.isDate(old, inSameDayAs: new), cal.isDate(selected, inSameDayAs: old) {
                    selected = new
                    month = new
                }
            }
            .sheet(isPresented: $adding) { LogEditor(date: selected, kind: .sewn) }
        }
    }

    private var header: some View {
        HStack {
            let m = cal.component(.month, from: month) - 1
            let y = cal.component(.year, from: month)
            Text(cal.component(.year, from: now) == y ? LV.monthNames[m] : "\(LV.monthNames[m]) \(y)")
                .font(Theme.title(32)).foregroundStyle(Theme.ink)
                .lineLimit(1).minimumScaleFactor(0.6)
            Spacer()
            monthButton("chevron.left", "Iepriekšējais mēnesis", -1)
            monthButton("chevron.right", "Nākamais mēnesis", 1)
        }
        .padding(.top, 8)
    }

    private func monthButton(_ symbol: String, _ label: String, _ delta: Int) -> some View {
        Button {
            month = cal.date(byAdding: .month, value: delta, to: month) ?? month
        } label: {
            Image(systemName: symbol)
                .frame(width: 44, height: 44)
                .background(.white, in: Circle())
                .foregroundStyle(Theme.ink)
        }
        .accessibilityLabel(label)
    }

    private var stats: some View {
        let sewDays = Set(monthLogs.filter { $0.kind == .sewn }.map { cal.startOfDay(for: $0.date) }).count
        let found = monthLogs.filter { $0.kind == .found }.count
        let done = monthLogs.filter { $0.kind == .done }.count
        return HStack(spacing: 8) {
            stat("\(sewDays)", "šūšanas dienas", Theme.thread)
            stat("\(found)", "atradumi", Theme.blue)
            stat("\(done)", "gatavi tērpi", Theme.sage)
        }
    }

    private func stat(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(Theme.title(22)).foregroundStyle(color)
            Text(label).font(.caption).foregroundStyle(Theme.muted).lineLimit(1).minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 12, radius: 16)
    }

    private var grid: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)
        return VStack(spacing: 6) {
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(["P", "O", "T", "C", "Pk", "S", "Sv"], id: \.self) { d in
                    Text(d).font(.caption.weight(.medium)).foregroundStyle(Theme.muted)
                }
                ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                    if let day { dayCell(day) } else { Color.clear.frame(height: 46) }
                }
            }
            HStack(spacing: 14) {
                legend("Šuvu", Theme.thread, 8)
                legend("Atradu", Theme.blue, 8)
                legend("Gatavs", Theme.sage, 12)
            }
            .font(.caption).foregroundStyle(Theme.muted)
            .padding(.top, 4)
        }
        .card(padding: 12, radius: 24)
    }

    private func legend(_ text: String, _ color: Color, _ size: CGFloat) -> some View {
        HStack(spacing: 5) { Circle().fill(color).frame(width: size, height: size); Text(text) }
    }

    private func dayCell(_ day: Date) -> some View {
        let dayLogs = logs.filter { cal.isDate($0.date, inSameDayAs: day) }
        let done = dayLogs.contains { $0.kind == .done }
        let isSelected = cal.isDate(day, inSameDayAs: selected)
        let isToday = cal.isDate(day, inSameDayAs: now)
        let isFuture = day > now
        let dots = Array(Set(dayLogs.filter { $0.kind != .done }.map(\.kind))).sorted { $0.rawValue < $1.rawValue }
        let fg: Color = isSelected || done ? .white : (isFuture ? Theme.muted : Theme.ink)

        return Button { selected = day } label: {
            VStack(spacing: 3) {
                Text("\(cal.component(.day, from: day))")
                    .font(.system(size: 15, weight: isSelected || isToday ? .bold : .medium))
                HStack(spacing: 3) {
                    ForEach(dots) { k in
                        Circle().fill(isSelected ? .white : Theme.color(for: k)).frame(width: 6, height: 6)
                    }
                }
                .frame(height: 6)
            }
            .foregroundStyle(fg)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(isSelected ? Theme.ink : (done ? Theme.sage : .clear), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(isToday && !isSelected ? Theme.thread : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(LV.format(day, "dMMMM") + (dayLogs.isEmpty ? "" : ", " + dayLogs.map(\.kind.title).joined(separator: ", ")))
    }

    private var dayDetail: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(LV.day(selected, "dMMMM", now: now) + (cal.isDate(selected, inSameDayAs: now) ? " · šodien" : ""))
                    .font(.headline).foregroundStyle(Theme.ink)
                Spacer()
                Button { adding = true } label: {
                    Label("Pievienot", systemImage: "plus")
                        .font(.footnote.weight(.medium))
                        .lineLimit(1).fixedSize()
                        .padding(.horizontal, 14).frame(minHeight: 36)
                        .background(Theme.ink, in: Capsule())
                        .foregroundStyle(.white)
                }
            }
            if selectedLogs.isEmpty {
                Text("Šajā dienā nekas nav atzīmēts. Pat 15 minūtes pie mašīnas skaitās!")
                    .font(.subheadline).foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card(padding: 14, radius: 16)
            }
            ForEach(selectedLogs) { log in
                HStack(spacing: 12) {
                    Text(log.kind.title)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8).frame(minWidth: 70).padding(.vertical, 5)
                        .background(Theme.color(for: log.kind), in: Capsule())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(log.title).font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink)
                        if !log.note.isEmpty {
                            Text(log.note).font(.footnote).foregroundStyle(Theme.muted)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .card(padding: 12, radius: 16)
                .contextMenu {
                    Button("Dzēst", role: .destructive) { context.delete(log); context.keep() }
                }
            }
        }
    }
}
