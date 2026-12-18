import SwiftUI
import SwiftData

struct IdeasView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SavedIdea.createdAt, order: .reverse) private var ideas: [SavedIdea]
    @Query private var garments: [Garment]
    @Query private var fabrics: [Fabric]

    @State private var category: GarmentCategory = .svarki
    @State private var loading = false
    @State private var errorMessage: String?
    @State private var showSaved = false
    @State private var drawing: Set<PersistentIdentifier> = []
    @State private var sketchErrors: [PersistentIdentifier: String] = [:]
    @AppStorage(Goal.countKey) private var goal = 4
    @AppStorage(Goal.periodKey) private var period = GoalPeriod.month

    private let categories: [GarmentCategory] = [.svarki, .bikses, .kleita, .krekls, .dzemperis, .zakete]

    private var stashMeters: Double { fabrics.reduce(0.0) { $0 + $1.meters } }

    private var shown: [SavedIdea] {
        showSaved ? ideas.filter { $0.isSaved || $0.isPlanned } : ideas.filter { $0.category == category }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Idejas tev").font(Theme.title(32)).foregroundStyle(Theme.ink)
                        Text("AI iesaka, ko šūt nākamo").font(.subheadline).foregroundStyle(Theme.muted)
                    }
                    .padding(.top, 8)

                    Label("Ņemu vērā tavu skapi (\(garments.count) tērpi) un audumu krājumus (\(stashMeters.meters) m).",
                          systemImage: "sparkles")
                        .font(.footnote).foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card(padding: 12, radius: 16)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            Chip(label: "Saglabātās", selected: showSaved, tint: Theme.sage) { showSaved = true }
                            ForEach(categories) { c in
                                Chip(label: c.plural, selected: !showSaved && category == c, tint: Theme.thread) {
                                    showSaved = false
                                    category = c
                                }
                            }
                        }
                    }

                    if !showSaved {
                        Button { Task { await generate() } } label: {
                            HStack {
                                if loading { ProgressView().tint(.white) } else { Image(systemName: "wand.and.stars") }
                                Text(loading ? "Domāju…" : "Ģenerēt idejas: \(category.plural.lowercased())")
                            }
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity).frame(height: 48)
                            .foregroundStyle(.white)
                            .background(Theme.ink, in: RoundedRectangle(cornerRadius: 14))
                        }
                        .disabled(loading)
                    }

                    if let errorMessage { ErrorBanner(message: errorMessage) }

                    if shown.isEmpty && !loading {
                        Text(showSaved
                             ? "Vēl nav saglabātu ideju. Spied “Saglabāt” pie idejas, kas patīk."
                             : "Spied pogu, un AI izdomās idejas, skatoties uz to, kas tev jau ir.")
                            .font(.subheadline).foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .card()
                    }

                    ForEach(shown) { idea in ideaCard(idea) }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .background(Theme.ground)
        }
    }

    private func ideaCard(_ idea: SavedIdea) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sketch(idea)
            VStack(alignment: .leading, spacing: 2) {
                Text(idea.title).font(Theme.title(20)).foregroundStyle(Theme.ink)
                Text(idea.category.title).font(.caption).foregroundStyle(Theme.muted)
            }
            Text(idea.why).font(.subheadline).foregroundStyle(Theme.ink.opacity(0.85))
            FlowTags(tags: [(idea.level, false, false), (idea.time, false, false), (idea.fabric, true, idea.usesStash)])
            if let url = photosURL(idea) {
                Link(destination: url) {
                    Label("Skatīt līdzīgus foto Pinterest", systemImage: "photo.on.rectangle.angled")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.blue)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
            }
            HStack(spacing: 8) {
                Button { idea.isSaved.toggle() } label: {
                    Text(idea.isSaved ? "Saglabāts ✓" : "Saglabāt")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity).frame(height: 46)
                        .foregroundStyle(Theme.ink)
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
                }
                Button { idea.isPlanned.toggle(); if idea.isPlanned { idea.isSaved = true } } label: {
                    Text(idea.isPlanned ? "Šīs nedēļas plānā ✓" : "Šūt šonedēļ")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity).frame(height: 46)
                        .foregroundStyle(.white)
                        .background(idea.isPlanned ? Theme.sage : Theme.ink, in: RoundedRectangle(cornerRadius: 14))
                }
            }
            .buttonStyle(.plain)
        }
        .card()
        .contextMenu {
            Button("Dzēst ideju", role: .destructive) { context.delete(idea) }
        }
    }

    @ViewBuilder private func sketch(_ idea: SavedIdea) -> some View {
        let id = idea.persistentModelID
        if !idea.sketchSVG.isEmpty {
            SketchView(svg: idea.sketchSVG)
                .frame(maxWidth: .infinity).frame(height: 340)
                .background(Theme.ground, in: RoundedRectangle(cornerRadius: 16))
                .accessibilityElement()
                .accessibilityLabel("Skice: \(idea.title)")
        } else if drawing.contains(id) {
            HStack(spacing: 10) {
                ProgressView()
                Text("Zīmēju skici…").font(.subheadline).foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity).frame(height: 340)
            .background(Theme.ground, in: RoundedRectangle(cornerRadius: 16))
        } else {
            if let message = sketchErrors[id] { ErrorBanner(message: message) }
            Button { Task { await draw(idea) } } label: {
                Label("Uzzīmēt skici", systemImage: "paintbrush.pointed")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity).frame(height: 56)
                    .background(Theme.ground, in: RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)
        }
    }

    private func photosURL(_ idea: SavedIdea) -> URL? {
        var parts = URLComponents(string: "https://www.pinterest.com/search/pins/")
        parts?.queryItems = [URLQueryItem(name: "q", value: idea.photoQuery.isEmpty ? idea.title : idea.photoQuery)]
        return parts?.url
    }

    // MARK: AI

    private struct Sketch: Decodable { let svg: String }

    private func draw(_ idea: SavedIdea) async {
        let id = idea.persistentModelID
        guard !drawing.contains(id) else { return }
        drawing.insert(id)
        sketchErrors[id] = nil
        defer { drawing.remove(id) }

        let schema: [String: Any] = [
            "type": "object",
            "properties": ["svg": ["type": "string", "description": "Viens pilns <svg>…</svg> elements"]],
            "required": ["svg"],
            "additionalProperties": false
        ]
        let prompt = """
        Draw a fashion illustration of this garment as one SVG.

        Garment: \(idea.title) (\(idea.category.title))
        In English: \(idea.photoQuery)
        Why it suits the wardrobe: \(idea.why)
        Fabric: \(idea.fabric)

        Show the whole garment from the front on a simple, faceless fashion-croquis figure, with the garment as the clear focus. Get the silhouette, length, neckline, sleeves, waist and closures right, so that a sewist could tell how it is cut. Use the fabric's real colour, and gradients, fold shadows, highlights and a subtle <pattern> so that it reads as that fabric (wool, linen, denim, knit). Add fine seam, dart, hem, pocket and button details. Use smooth curves, not boxes.

        Technical: viewBox="0 0 300 400", no width or height attributes, transparent background, no text, no scripts, no external images or fonts. Keep it under about 7000 characters.
        """
        do {
            let data = try await ClaudeClient.json(
                system: "You are a fashion illustrator who draws elegant, realistic garment sketches in SVG.",
                content: [ClaudeClient.text(prompt)],
                schema: schema,
                effort: "low")
            guard let svg = try? JSONDecoder().decode(Sketch.self, from: data).svg,
                  let start = svg.range(of: "<svg"),
                  let end = svg.range(of: "</svg>", options: .backwards),
                  start.lowerBound < end.lowerBound else { throw ClaudeClient.ClaudeError.badResponse }
            // The idea may have been deleted while the sketch was being drawn.
            guard !idea.isDeleted, idea.modelContext != nil else { return }
            idea.sketchSVG = String(svg[start.lowerBound..<end.upperBound])
        } catch {
            sketchErrors[id] = error.localizedDescription
        }
    }

    private struct IdeaList: Decodable {
        struct Item: Decodable {
            let title: String
            let why: String
            let level: String
            let time: String
            let fabric: String
            let uses_stash: Bool
            let photo_query: String
        }
        let ideas: [Item]
    }

    private func generate() async {
        // Keep the category that was asked for, even if another chip is tapped meanwhile.
        let category = self.category
        loading = true
        errorMessage = nil
        defer { loading = false }

        let wardrobe = garments.isEmpty ? "Skapis vēl ir tukšs." : garments.map {
            "- \($0.name) (\($0.category.title), \($0.status.title)\($0.fabricNote.isEmpty ? "" : ", audums: \($0.fabricNote)"))"
        }.joined(separator: "\n")
        let stash = fabrics.isEmpty ? "Krājumos nav audumu." : fabrics.map {
            "- \($0.name): \($0.kind), \($0.color), \($0.meters.meters) m, platums \($0.widthCm) cm"
        }.joined(separator: "\n")
        let earlier = ideas.filter { $0.category == category }.map(\.title).joined(separator: "; ")

        let prompt = """
        Kategorija: \(category.plural)

        Mans skapis:
        \(wardrobe)

        Mani audumu krājumi:
        \(stash)

        Jau ieteiktās idejas (neatkārto): \(earlier.isEmpty ? "nav" : earlier)

        Iesaki 3 idejas šajā kategorijā. Ja kāds krājumu audums der un tā metru pietiek, izmanto to un norādi to laukā fabric kā "No krājumiem: <audums> <metri> m" un uses_stash = true. Ja jāpērk, raksti "Jāpērk: <audums> <metri> m" un uses_stash = false. Laukā why paskaidro 1–2 teikumos, kāpēc tieši šī ideja der manam skapim.
        """

        let item: [String: Any] = [
            "type": "object",
            "properties": [
                "title": ["type": "string"],
                "why": ["type": "string"],
                "level": ["type": "string", "enum": ["Viegli", "Vidēji", "Grūti"]],
                "time": ["type": "string", "description": "Piem. '~5 st · 2 vakari'"],
                "fabric": ["type": "string"],
                "uses_stash": ["type": "boolean"],
                "photo_query": ["type": "string", "description": "3-6 English words for finding photos of a similar garment, e.g. 'grey wool a-line midi skirt'"]
            ],
            "required": ["title", "why", "level", "time", "fabric", "uses_stash", "photo_query"],
            "additionalProperties": false
        ]
        let schema: [String: Any] = [
            "type": "object",
            "properties": ["ideas": ["type": "array", "items": item]],
            "required": ["ideas"],
            "additionalProperties": false
        ]

        do {
            let data = try await ClaudeClient.json(
                system: "Tu esi pieredzējusi šuvēja un stila padomdevēja. Palīdz cilvēkam, kurš šuj sev drēbes. Mērķis: \(goal) \(Goal.garments(goal)) \(period.locative). Atbildi latviski, īsi un konkrēti.",
                content: [ClaudeClient.text(prompt)],
                schema: schema,
                effort: "medium")
            guard let list = try? JSONDecoder().decode(IdeaList.self, from: data), !list.ideas.isEmpty else {
                throw ClaudeClient.ClaudeError.badResponse
            }
            // Drop old ideas of this category that the user did not keep.
            for old in ideas where old.category == category && !old.isSaved && !old.isPlanned {
                context.delete(old)
            }
            var fresh: [SavedIdea] = []
            for i in list.ideas.prefix(3) {
                let idea = SavedIdea(title: i.title, category: category, why: i.why, level: i.level,
                                     time: i.time, fabric: i.fabric, usesStash: i.uses_stash)
                idea.photoQuery = i.photo_query
                context.insert(idea)
                fresh.append(idea)
            }
            // Saving now gives each idea its permanent ID, which the sketch progress is tracked by.
            try context.save()
            // The ideas are readable at once; the sketches fill in as they are drawn.
            for idea in fresh { Task { await draw(idea) } }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// Small rounded tags that wrap onto new lines.
struct FlowTags: View {
    /// (text, isFabric, fromStash)
    let tags: [(String, Bool, Bool)]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { content }
            VStack(alignment: .leading, spacing: 6) { content }
        }
    }

    @ViewBuilder private var content: some View {
        ForEach(Array(tags.enumerated()), id: \.offset) { _, tag in
            if !tag.0.isEmpty {
                Text(tag.0)
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .foregroundStyle(tag.1 ? (tag.2 ? Theme.sage : Theme.thread) : Theme.ink)
                    .background(tag.1 ? (tag.2 ? Theme.sageSoft : Theme.threadSoft) : Theme.ground, in: Capsule())
            }
        }
    }
}
