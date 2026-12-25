import SwiftUI
import SwiftData

/// Adds something to a calendar day: work on a project, a finished garment, or a find.
struct LogEditor: View {
    private enum Choice: Equatable {
        case none
        case project(PersistentIdentifier)
        case new
        case other
    }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Garment.createdAt, order: .reverse) private var garments: [Garment]
    @Query(sort: \Fabric.createdAt, order: .reverse) private var fabrics: [Fabric]

    let date: Date
    @State var kind: LogKind

    @State private var choice: Choice = .none
    @State private var title = ""
    @State private var category: GarmentCategory = .kleita
    @State private var note = ""
    @State private var isCut = false
    @State private var isSewn = false
    @State private var photo: Data?
    @State private var loaded = false

    private var projects: [Garment] { garments.filter { $0.status == .inProgress } }

    private var selectedProject: Garment? {
        guard case .project(let id) = choice else { return nil }
        return projects.first { $0.persistentModelID == id }
    }

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var canSave: Bool {
        if kind == .found { return !trimmedTitle.isEmpty }
        switch choice {
        case .none: return false
        case .project: return selectedProject != nil
        case .new, .other: return !trimmedTitle.isEmpty
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(LV.day(date, "EEEEdMMMM"))
                        .font(.headline).foregroundStyle(Theme.ink)

                    VStack(spacing: 8) {
                        kindRow(.sewn, "scissors", "Strādāju pie tērpa", "Griezu, šuvu, laikoju…")
                        kindRow(.done, "checkmark", "Pabeidzu tērpu", "Atzīmē projektu kā gatavu")
                        kindRow(.found, "magnifyingglass", "Atradu vai nopirku", "Audumu, piegrieztni, ideju")
                    }

                    if kind == .found {
                        TextFieldBox(label: "Ko atradi?", text: $title, prompt: "Piem., lina audums 3 m")
                    } else {
                        projectPicker
                        details
                    }

                    if kind != .done {
                        TextFieldBox(label: "Piezīme", text: $note, prompt: "Piem., iešuvu kabatas, 40 min", axis: .vertical)
                    }
                }
                .padding(20)
            }
            .background(Theme.ground)
            .navigationTitle("Jauns ieraksts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Atcelt") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Saglabāt") { save() }.disabled(!canSave)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                preselect()
            }
            .onChange(of: kind) { _, _ in preselect() }
        }
    }

    // MARK: Pieces

    private func kindRow(_ k: LogKind, _ symbol: String, _ label: String, _ hint: String) -> some View {
        optionRow(selected: kind == k, tint: Theme.color(for: k)) { kind = k } icon: {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Theme.color(for: k), in: Circle())
        } text: {
            Text(label).font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink)
            Text(hint).font(.footnote).foregroundStyle(Theme.muted)
        }
    }

    @ViewBuilder private var projectPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel(text: kind == .done ? "Kurš tērps ir gatavs?" : "Pie kura projekta strādāji?")
            ForEach(projects) { g in
                let id = g.persistentModelID
                optionRow(selected: choice == .project(id), tint: Theme.color(for: kind)) { select(g) } icon: {
                    PhotoTile(data: g.photo, symbol: g.category.symbol, radius: 10)
                        .frame(width: 44, height: 52)
                } text: {
                    Text(g.name).font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink)
                    Text(stage(g)).font(.footnote).foregroundStyle(Theme.muted)
                }
            }
            plainRow(.new, "plus", kind == .done ? "Cits tērps, kura te nav" : "Jauns projekts")
            if kind == .sewn { plainRow(.other, "ellipsis", "Kas cits, bez projekta") }
        }
    }

    private func plainRow(_ value: Choice, _ symbol: String, _ label: String) -> some View {
        optionRow(selected: choice == value, tint: Theme.color(for: kind)) {
            choice = value
            isCut = false
            isSewn = false
            photo = nil
        } icon: {
            Image(systemName: symbol).foregroundStyle(Theme.ink).frame(width: 44, height: 32)
        } text: {
            Text(label).font(.subheadline.weight(.medium)).foregroundStyle(Theme.ink)
        }
    }

    @ViewBuilder private var details: some View {
        if choice == .new || choice == .other {
            TextFieldBox(label: choice == .new ? "Tērpa nosaukums" : "Ko darīji?", text: $title,
                         prompt: choice == .new ? "Piem., Lina krekls" : "Piem., saīsināju bikses")
        }
        if choice == .new {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(GarmentCategory.allCases) { c in
                        Chip(label: c.title, selected: category == c) { category = c }
                    }
                }
            }
        }
        if kind == .sewn, choice == .new || selectedProject != nil {
            VStack(spacing: 0) {
                Toggle("Piegriezts", isOn: $isCut).padding(.vertical, 10)
                Divider()
                Toggle("Sašūts", isOn: $isSewn).padding(.vertical, 10)
            }
            .foregroundStyle(Theme.ink)
            .card(padding: 14, radius: 16)
        }
        if kind == .done, choice == .new || selectedProject != nil {
            PhotoInput(data: $photo, placeholder: "Nofočē gatavo tērpu!", height: 260)
            Text("Tērps nonāks skapī un ieskaitīsies mērķī. Foto vari pievienot arī vēlāk.")
                .font(.footnote).foregroundStyle(Theme.muted)
        }
    }

    private func optionRow<Icon: View, Label: View>(
        selected: Bool, tint: Color, action: @escaping () -> Void,
        @ViewBuilder icon: () -> Icon, @ViewBuilder text: () -> Label
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                icon()
                VStack(alignment: .leading, spacing: 2) { text() }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? tint : Theme.muted)
            }
            .padding(12)
            .background(.white, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(selected ? tint : Theme.line, lineWidth: selected ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func stage(_ g: Garment) -> String {
        if g.isSewn { return "\(g.category.title) · sašūts" }
        if g.isCut { return "\(g.category.title) · piegriezts" }
        return "\(g.category.title) · iesākts"
    }

    // MARK: Actions

    private func select(_ g: Garment) {
        choice = .project(g.persistentModelID)
        isCut = g.isCut
        isSewn = g.isSewn
        photo = g.photo
    }

    /// Picks the obvious project. Finishing is never guessed when there are several.
    private func preselect() {
        if kind == .found { return }
        if let g = selectedProject { select(g); return }
        if projects.isEmpty {
            choice = .new
        } else if let g = projects.first, kind == .sewn || projects.count == 1 {
            select(g)
        } else {
            choice = .none
        }
    }

    private func save() {
        // Today keeps the real time; other days get noon so they stay on that date.
        let cal = LV.calendar
        let when = cal.isDateInToday(date) ? Date() : (cal.date(bySettingHour: 12, minute: 0, second: 0, of: date) ?? date)

        if kind == .found || choice == .other {
            context.insert(SewLog(date: when, kind: kind, title: trimmedTitle, note: note))
            context.keep()
            dismiss()
            return
        }

        let garment: Garment
        if let selectedProject {
            garment = selectedProject
        } else {
            garment = Garment(name: trimmedTitle, category: category)
            context.insert(garment)
        }

        if kind == .done {
            garment.photo = photo
            garment.finish(on: when, fabric: garment.fabric(in: fabrics), context: context)
        } else {
            garment.isCut = isCut
            garment.isSewn = isSewn
            context.insert(SewLog(date: when, kind: .sewn, title: garment.name, note: note))
        }
        context.keep()
        dismiss()
    }
}
