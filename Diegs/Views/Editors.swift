import SwiftUI
import SwiftData

// MARK: - Garment

struct GarmentEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Fabric.createdAt, order: .reverse) private var fabrics: [Fabric]

    let garment: Garment?
    var finishNow = false

    @State private var name = ""
    @State private var category: GarmentCategory = .kleita
    @State private var status: GarmentStatus = .inProgress
    @State private var photo: Data?
    @State private var isCut = false
    @State private var isSewn = false
    @State private var fabricID: PersistentIdentifier?
    @State private var meters: Double = 0
    @State private var loaded = false

    private var alreadyDeducted: Bool { garment?.stashDeducted ?? false }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    PhotoInput(data: $photo, placeholder: finishNow ? "Nofočē gatavo tērpu!" : "Tērpa foto", height: 300)

                    TextFieldBox(label: "Nosaukums", text: $name, prompt: "Piem., Lina krekls")

                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel(text: "Kategorija")
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(GarmentCategory.allCases) { c in
                                    Chip(label: c.title, selected: category == c) { category = c }
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel(text: "Statuss")
                        Picker("Statuss", selection: $status) {
                            ForEach(GarmentStatus.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }

                    if status == .inProgress {
                        VStack(spacing: 0) {
                            Toggle("Piegriezts", isOn: $isCut).padding(.vertical, 10)
                            Divider()
                            Toggle("Sašūts", isOn: $isSewn).padding(.vertical, 10)
                        }
                        .card(padding: 14, radius: 16)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        FieldLabel(text: "Audums no krājumiem")
                        if fabrics.isEmpty {
                            Text("Krājumos vēl nav audumu. Pievieno tos skapī → Audumu krājumi.")
                                .font(.footnote).foregroundStyle(Theme.muted)
                        } else {
                            Picker("Audums", selection: $fabricID) {
                                Text("Nav izvēlēts").tag(PersistentIdentifier?.none)
                                ForEach(fabrics) { f in
                                    Text("\(f.name) · \(f.meters.meters) m").tag(Optional(f.persistentModelID))
                                }
                            }
                            .disabled(alreadyDeducted)
                            if fabricID != nil {
                                MetersStepper(label: "Cik metru izlieto?", value: $meters)
                                    .disabled(alreadyDeducted)
                                Text(alreadyDeducted
                                     ? "Šie metri jau ir atņemti no krājumiem."
                                     : "Kad tērps būs gatavs, šie metri paši atņemsies no krājumiem.")
                                    .font(.footnote).foregroundStyle(Theme.sage)
                            }
                        }
                    }
                    .card(padding: 14, radius: 16)

                    if let garment {
                        Button(role: .destructive) {
                            context.delete(garment)
                            dismiss()
                        } label: {
                            Text("Dzēst tērpu").frame(maxWidth: .infinity).frame(height: 44)
                        }
                    }
                }
                .padding(20)
            }
            .background(Theme.ground)
            .navigationTitle(garment == nil ? "Jauns tērps" : "Tērps")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Atcelt") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Saglabāt") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let g = garment {
            name = g.name
            category = g.category
            status = g.status
            photo = g.photo
            isCut = g.isCut
            isSewn = g.isSewn
            meters = g.metersUsed
            fabricID = fabrics.first(where: { $0.name == g.fabricNote })?.persistentModelID
        }
        if finishNow { status = .done }
    }

    private func save() {
        let g: Garment
        if let garment { g = garment } else {
            g = Garment(name: name, category: category)
            context.insert(g)
        }
        let wasFinished = g.status != .inProgress
        g.name = name.trimmingCharacters(in: .whitespaces)
        g.category = category
        g.status = status
        g.photo = photo
        g.isCut = isCut
        g.isSewn = isSewn

        let fabric = fabrics.first(where: { $0.persistentModelID == fabricID })
        if !g.stashDeducted {
            g.fabricNote = fabric?.name ?? ""
            g.metersUsed = fabric == nil ? 0 : meters
        }

        if status != .inProgress {
            if !wasFinished {
                g.finishedAt = Date()
                context.insert(SewLog(kind: .done, title: g.name, note: "Gatavs! Pievienots skapim"))
            }
            if !g.stashDeducted, let fabric, g.metersUsed > 0 {
                fabric.meters = max(0, ((fabric.meters - g.metersUsed) * 10).rounded() / 10)
                fabric.note = "−\(g.metersUsed.meters) m: \(g.name)"
                g.stashDeducted = true
            }
        } else {
            g.finishedAt = nil
        }
        dismiss()
    }
}

// MARK: - Fabric

struct FabricEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let fabric: Fabric?

    @State private var name = ""
    @State private var kind = ""
    @State private var color = ""
    @State private var meters: Double = 1.5
    @State private var widthCm = 150
    @State private var goodFor = ""
    @State private var photo: Data?
    @State private var loaded = false
    @State private var recognizing = false
    @State private var aiError: String?
    @State private var aiDone = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    PhotoInput(data: $photo, placeholder: "Nofotografē audumu")

                    VStack(alignment: .leading, spacing: 10) {
                        Button {
                            Task { await recognize() }
                        } label: {
                            HStack {
                                if recognizing { ProgressView().tint(.white) } else { Image(systemName: "sparkles") }
                                Text(recognizing ? "AI skatās bildi…" : "Atpazīt audumu no foto")
                            }
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity).frame(height: 46)
                            .foregroundStyle(.white)
                            .background(photo == nil ? Theme.muted : Theme.thread, in: RoundedRectangle(cornerRadius: 14))
                        }
                        .disabled(photo == nil || recognizing)
                        if aiDone {
                            Text("AI aizpildīja laukus — pārbaudi un izlabo, ja vajag.")
                                .font(.footnote).foregroundStyle(Theme.sage)
                        }
                        if let aiError { ErrorBanner(message: aiError) }
                    }

                    TextFieldBox(label: "Nosaukums", text: $name, prompt: "Piem., Pelēka vilna")
                    HStack(spacing: 12) {
                        TextFieldBox(label: "Veids", text: $kind, prompt: "Vilna")
                        TextFieldBox(label: "Krāsa", text: $color, prompt: "Pelēka")
                    }
                    MetersStepper(label: "Cik daudz ir?", value: $meters)
                    Text(hint).font(.footnote).foregroundStyle(Theme.sage)

                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel(text: "Platums")
                        Stepper("\(widthCm) cm", value: $widthCm, in: 50...320, step: 5)
                            .card(padding: 12, radius: 14)
                    }
                    TextFieldBox(label: "Der (piezīme)", text: $goodFor, prompt: "Piem., svārki, tops", axis: .vertical)

                    if let fabric {
                        Button(role: .destructive) {
                            context.delete(fabric)
                            dismiss()
                        } label: {
                            Text("Dzēst audumu").frame(maxWidth: .infinity).frame(height: 44)
                        }
                    }
                }
                .padding(20)
            }
            .background(Theme.ground)
            .navigationTitle(fabric == nil ? "Jauns audums" : "Audums")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Atcelt") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Saglabāt") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear(perform: load)
        }
    }

    private var hint: String {
        switch meters {
        case 2.5...: return "Pietiek biksēm, kleitai vai žaketei"
        case 1.2..<2.5: return "Pietiek svārkiem vai topam"
        case 0.6..<1.2: return "Pietiek topiņam vai bērna apģērbam"
        default: return "Atlikums: kabatām, oderēm, aksesuāriem"
        }
    }

    private func load() {
        guard !loaded, let f = fabric else { loaded = true; return }
        loaded = true
        name = f.name; kind = f.kind; color = f.color; meters = f.meters
        widthCm = f.widthCm; goodFor = f.goodFor; photo = f.photo
    }

    private func save() {
        let f: Fabric
        if let fabric { f = fabric } else {
            f = Fabric(name: name)
            context.insert(f)
            context.insert(SewLog(kind: .found, title: name.trimmingCharacters(in: .whitespaces), note: "\(meters.meters) m pievienoti krājumiem"))
        }
        f.name = name.trimmingCharacters(in: .whitespaces)
        f.kind = kind
        f.color = color
        f.meters = meters
        f.widthCm = widthCm
        f.goodFor = goodFor
        f.photo = photo
        dismiss()
    }

    private struct Recognition: Decodable {
        let name: String
        let kind: String
        let color: String
        let width_cm: Int
        let good_for: String
    }

    private func recognize() async {
        guard let photo, let small = ImageUtil.forAI(photo) else { return }
        recognizing = true
        aiError = nil
        defer { recognizing = false }
        let schema: [String: Any] = [
            "type": "object",
            "properties": [
                "name": ["type": "string", "description": "Īss nosaukums latviski, piem. 'Pelēka vilna'"],
                "kind": ["type": "string", "description": "Auduma veids latviski, piem. vilna, lins, kokvilna, zīds, džinss, trikotāža, fliteri, tvīds, viskoze"],
                "color": ["type": "string", "description": "Krāsa latviski"],
                "width_cm": ["type": "integer", "description": "Tipiskais auduma platums cm (parasti 110-160)"],
                "good_for": ["type": "string", "description": "Ko no šāda auduma var šūt, 2-4 vārdi latviski"]
            ],
            "required": ["name", "kind", "color", "width_cm", "good_for"],
            "additionalProperties": false
        ]
        do {
            let data = try await ClaudeClient.json(
                system: "Tu esi pieredzējusi šuvēja, kas palīdz uzskaitīt audumu krājumus. Atbildi latviski.",
                content: [ClaudeClient.image(jpeg: small),
                          ClaudeClient.text("Kāds audums ir šajā bildē? Novērtē veidu, krāsu, tipisko platumu un kam tas der.")],
                schema: schema)
            let r = try JSONDecoder().decode(Recognition.self, from: data)
            if name.isEmpty || aiDone { name = r.name }
            kind = r.kind
            color = r.color
            widthCm = min(320, max(50, r.width_cm))
            goodFor = r.good_for
            aiDone = true
        } catch {
            aiError = error.localizedDescription
        }
    }
}

// MARK: - Calendar log

struct LogEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let date: Date
    @State var kind: LogKind
    @State var title: String = ""
    @State private var note = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(LV.format(date, "EEEEdMMMM").capitalized)
                        .font(.headline)
                    Picker("Veids", selection: $kind) {
                        ForEach([LogKind.sewn, .found]) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    TextFieldBox(label: kind == .found ? "Ko atradi?" : "Pie kā strādāji?", text: $title,
                                 prompt: kind == .found ? "Piem., lina audums 3 m" : "Piem., Lina krekls")
                    TextFieldBox(label: "Piezīme", text: $note, prompt: "Piem., iešuvu kabatas, 40 min", axis: .vertical)
                    Text("Gatavu tērpu atzīmē skapī vai ar pogu “Gatavs!” sākumā — tad tas nonāk skapī.")
                        .font(.footnote).foregroundStyle(Theme.muted)
                }
                .padding(20)
            }
            .background(Theme.ground)
            .navigationTitle("Jauns ieraksts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Atcelt") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Saglabāt") {
                        context.insert(SewLog(date: date, kind: kind, title: title.trimmingCharacters(in: .whitespaces), note: note))
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
