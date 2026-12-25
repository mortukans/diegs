import SwiftUI
import SwiftData

struct WardrobeView: View {
    let now: Date

    enum WardrobeSection: String { case garments, fabrics }

    @Query(sort: \Garment.createdAt, order: .reverse) private var garments: [Garment]
    @Query(sort: \Fabric.createdAt, order: .reverse) private var fabrics: [Fabric]
    @AppStorage(Goal.countKey) private var goal = 4
    @AppStorage(Goal.periodKey) private var period = GoalPeriod.month

    @State private var section: WardrobeSection = .garments
    @State private var category: GarmentCategory?
    @State private var fabricFilter = 0
    @State private var editGarment: Garment?
    @State private var editFabric: Fabric?
    @State private var newGarment = false
    @State private var newFabric = false

    private var cal: Calendar { LV.calendar }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Mans skapis").font(Theme.title(32)).foregroundStyle(Theme.ink)
                        Spacer()
                        Button {
                            if section == .garments { newGarment = true } else { newFabric = true }
                        } label: {
                            Image(systemName: "plus")
                                .font(.headline)
                                .frame(width: 44, height: 44)
                                .background(Theme.ink, in: Circle())
                                .foregroundStyle(.white)
                        }
                        .accessibilityLabel(section == .garments ? "Pievienot tērpu" : "Pievienot audumu")
                    }
                    .padding(.top, 8)

                    Picker("Sadaļa", selection: $section) {
                        Text("Tērpi · \(garments.count)").tag(WardrobeSection.garments)
                        Text("Audumu krājumi · \(fabrics.count)").tag(WardrobeSection.fabrics)
                    }
                    .pickerStyle(.segmented)

                    if section == .garments { garmentsSection } else { fabricsSection }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .background(Theme.ground)
            .sheet(item: $editGarment) { GarmentEditor(garment: $0) }
            .sheet(item: $editFabric) { FabricEditor(fabric: $0) }
            .sheet(isPresented: $newGarment) { GarmentEditor(garment: nil, finishNow: true) }
            .sheet(isPresented: $newFabric) { FabricEditor(fabric: nil) }
        }
    }

    // MARK: Garments

    private var garmentsSection: some View {
        let shown = garments.filter { category == nil || $0.category == category }
        return VStack(alignment: .leading, spacing: 14) {
            yearCard

            Button { newGarment = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: "camera.fill")
                        .frame(width: 44, height: 44)
                        .background(Theme.thread, in: Circle())
                        .foregroundStyle(.white)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Pabeidzi tērpu? Nofočē to!").font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink)
                        Text("Foto nonāk skapī, izlietotais audums atņemas no krājumiem")
                            .font(.footnote).foregroundStyle(Theme.muted)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(Theme.threadSoft, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.thread.opacity(0.35), style: StrokeStyle(lineWidth: 2, dash: [6])))
            }
            .buttonStyle(.plain)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Chip(label: "Viss", selected: category == nil) { category = nil }
                    ForEach(GarmentCategory.allCases) { c in
                        Chip(label: c.plural, selected: category == c) { category = c }
                    }
                }
            }

            if shown.isEmpty {
                Text(garments.isEmpty
                     ? "Skapis vēl ir tukšs. Pievieno savu pirmo tērpu ar foto!"
                     : "Šajā kategorijā vēl nav neviena tērpa.")
                    .font(.subheadline).foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(shown) { g in
                    Button { editGarment = g } label: { garmentCard(g) }.buttonStyle(.plain)
                }
            }
        }
    }

    private var yearCard: some View {
        let year = cal.component(.year, from: now)
        let finished = garments.compactMap(\.finishedAt).filter { cal.component(.year, from: $0) == year }
        let perMonth = (1...12).map { m in finished.filter { cal.component(.month, from: $0) == m }.count }
        let maxCount = max(perMonth.max() ?? 1, 1)
        let target = goal * period.perYear
        let monthTarget = max(1, Double(target) / 12)
        return HStack(alignment: .bottom, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(String(year)). gadā sašūti").font(.caption).foregroundStyle(Theme.muted)
                Text("\(finished.count)").font(Theme.title(40)).foregroundStyle(Theme.ink)
                Text("no \(target) · \(target > 0 ? finished.count * 100 / target : 0)%")
                    .font(.caption).foregroundStyle(Theme.muted)
            }
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(0..<12, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Double(perMonth[i]) >= monthTarget ? Theme.thread : Theme.thread.opacity(0.3))
                        .frame(height: max(4, CGFloat(perMonth[i]) / CGFloat(maxCount) * 72))
                }
            }
            .frame(height: 72, alignment: .bottom)
            .accessibilityElement()
            .accessibilityLabel("Sašūtie tērpi pa mēnešiem: " + perMonth.map(String.init).joined(separator: ", "))
        }
        .card()
    }

    private func garmentCard(_ g: Garment) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                PhotoTile(data: g.photo, symbol: g.category.symbol, tint: Theme.sageSoft)
                    .frame(height: 150)
                    .frame(maxWidth: .infinity)
                Text(g.status == .inProgress ? "Procesā \(Int(g.progress * 100))%" : g.status.title)
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(.white.opacity(0.9), in: Capsule())
                    .foregroundStyle(g.status == .inProgress ? Theme.sage : Theme.ink)
                    .padding(8)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(g.name).font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink).lineLimit(1)
                Text(garmentMeta(g)).font(.caption).foregroundStyle(Theme.muted).lineLimit(1)
            }
            .padding(.horizontal, 4).padding(.bottom, 4)
        }
        .padding(8)
        .background(.white, in: RoundedRectangle(cornerRadius: 20))
    }

    private func garmentMeta(_ g: Garment) -> String {
        var parts: [String] = []
        if !g.fabricNote.isEmpty { parts.append(g.metersUsed > 0 ? "\(g.fabricNote) \(g.metersUsed.meters) m" : g.fabricNote) }
        if let d = g.finishedAt { parts.append(LV.day(d, "dMMM", now: now)) }
        return parts.isEmpty ? g.category.title : parts.joined(separator: " · ")
    }

    // MARK: Fabrics

    private var fabricsSection: some View {
        let total = fabrics.reduce(0.0) { $0 + $1.meters }
        let shown: [Fabric] = fabrics.filter {
            switch fabricFilter {
            case 1: return $0.meters >= 1.2
            case 2: return $0.meters < 1.2
            default: return true
            }
        }
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(total.meters) m").font(Theme.title(34))
                    Text("audumu mājās").font(.subheadline).foregroundStyle(.white.opacity(0.75))
                }
                Text("AI idejas ņem vērā šos audumus, un pabeigtie tērpi paši atņem izlietotos metrus.")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.9))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Theme.ink, in: RoundedRectangle(cornerRadius: 24))

            HStack(spacing: 8) {
                Chip(label: "Visi", selected: fabricFilter == 0) { fabricFilter = 0 }
                Chip(label: "Pietiek tērpam", selected: fabricFilter == 1) { fabricFilter = 1 }
                Chip(label: "Atlikumi", selected: fabricFilter == 2) { fabricFilter = 2 }
            }

            if shown.isEmpty {
                Text(fabrics.isEmpty
                     ? "Nofotografē savus audumus — AI pats atpazīs veidu un krāsu, tev tikai jāieliek metri."
                     : "Šeit nekā nav.")
                    .font(.subheadline).foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
            }

            LazyVStack(spacing: 14) {
                ForEach(shown) { f in
                    Button { editFabric = f } label: { fabricRow(f) }.buttonStyle(.plain)
                }
            }
        }
    }

    private func fabricRow(_ f: Fabric) -> some View {
        HStack(spacing: 12) {
            PhotoTile(data: f.photo, symbol: "square.stack.3d.up", tint: Color(white: 0.9))
                .frame(width: 88, height: 88)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(f.name).font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink).lineLimit(1)
                    Spacer()
                    Text("\(f.meters.meters) m").font(Theme.title(18)).foregroundStyle(Theme.ink)
                }
                Text([f.kind, "\(f.widthCm) cm"].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(Theme.muted)
                if !f.note.isEmpty {
                    Text(f.note).font(.caption).foregroundStyle(Theme.muted).lineLimit(1)
                }
                if !f.goodFor.isEmpty {
                    Text("Der: \(f.goodFor)").font(.caption.weight(.bold)).foregroundStyle(Theme.thread).lineLimit(1)
                }
            }
        }
        .card(padding: 10, radius: 20)
    }
}
