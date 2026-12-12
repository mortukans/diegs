import SwiftUI
import SwiftData

struct RecapPoint: Codable, Hashable {
    let label: String
    let text: String
}

struct JournalView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \JournalEntry.date, order: .reverse) private var entries: [JournalEntry]
    @Query(sort: \SewLog.date, order: .reverse) private var logs: [SewLog]
    @Query private var garments: [Garment]

    @StateObject private var recorder = SpeechRecorder()
    @State private var typed = ""
    @State private var monthly = false
    @State private var loading = false
    @State private var errorMessage: String?
    @AppStorage("recapWeek") private var recapWeekJSON = ""
    @AppStorage("recapMonth") private var recapMonthJSON = ""

    private var cal: Calendar { LV.calendar }

    private var recap: [RecapPoint] {
        let json = monthly ? recapMonthJSON : recapWeekJSON
        guard let data = json.data(using: .utf8) else { return [] }
        return (try? JSONDecoder().decode([RecapPoint].self, from: data)) ?? []
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Žurnāls").font(Theme.title(32)).foregroundStyle(Theme.ink)
                        Text("Ierunā, kā gāja — AI apkopos").font(.subheadline).foregroundStyle(Theme.muted)
                    }
                    .padding(.top, 8)

                    recordCard
                    typeCard
                    recapCard
                    entryList
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .background(Theme.ground)
            .scrollDismissesKeyboard(.interactively)
        }
    }

    // MARK: Recording

    private var recordCard: some View {
        HStack(spacing: 16) {
            Button {
                if recorder.isRecording { finishRecording() } else { Task { await recorder.start() } }
            } label: {
                ZStack {
                    Circle().fill(Color(red: 0.89, green: 0.35, blue: 0.24))
                    if recorder.isRecording {
                        RoundedRectangle(cornerRadius: 5).fill(.white).frame(width: 22, height: 22)
                    } else {
                        Image(systemName: "mic.fill").font(.system(size: 28)).foregroundStyle(.white)
                    }
                }
                .frame(width: 72, height: 72)
                .overlay(Circle().stroke(.white.opacity(0.15), lineWidth: 4))
            }
            .accessibilityLabel(recorder.isRecording ? "Apturēt ierakstu" : "Sākt balss ierakstu")

            VStack(alignment: .leading, spacing: 6) {
                if recorder.isRecording {
                    Text("Klausos… \(timeString(recorder.seconds))").font(.headline)
                    Text(recorder.transcript.isEmpty ? "Runā!" : recorder.transcript)
                        .font(.footnote).italic()
                        .foregroundStyle(.white.opacity(0.8))
                        .lineLimit(3)
                } else {
                    Text("Pastāsti par šodienu").font(.headline)
                    Text("Ko šuvi, kas izdevās, kas kaitināja? Pietiek ar 30 sekundēm.")
                        .font(.footnote).foregroundStyle(.white.opacity(0.75))
                }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(18)
        .background(Theme.ink, in: RoundedRectangle(cornerRadius: 24))
        .overlay(alignment: .bottom) {
            if let msg = recorder.errorMessage {
                Text(msg).font(.caption).foregroundStyle(.white)
                    .padding(8).frame(maxWidth: .infinity)
                    .background(Theme.thread, in: RoundedRectangle(cornerRadius: 12))
                    .offset(y: 40)
            }
        }
        .padding(.bottom, recorder.errorMessage == nil ? 0 : 44)
    }

    private var typeCard: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("…vai uzraksti", text: $typed, axis: .vertical)
                .lineLimit(1...5)
                .padding(12)
                .background(.white, in: RoundedRectangle(cornerRadius: 14))
            if !typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Button {
                    context.insert(JournalEntry(text: typed.trimmingCharacters(in: .whitespacesAndNewlines)))
                    typed = ""
                } label: {
                    Image(systemName: "arrow.up").font(.headline)
                        .frame(width: 44, height: 44)
                        .background(Theme.thread, in: Circle())
                        .foregroundStyle(.white)
                }
                .accessibilityLabel("Saglabāt ierakstu")
            }
        }
    }

    private func finishRecording() {
        let seconds = recorder.seconds
        recorder.stop()
        let text = recorder.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            context.insert(JournalEntry(text: text, durationSec: seconds))
        }
    }

    private func timeString(_ s: Int) -> String { String(format: "%d:%02d", s / 60, s % 60) }

    // MARK: Recap

    private var recapCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Kopsavilkums").font(Theme.title(19)).foregroundStyle(Theme.ink)
                Spacer()
                Picker("Periods", selection: $monthly) {
                    Text("Nedēļa").tag(false)
                    Text("Mēnesis").tag(true)
                }
                .pickerStyle(.segmented)
                .frame(width: 170)
            }
            if recap.isEmpty {
                Text("AI izlasīs tavus ierakstus un kalendāru un pastāstīs, kas sašūts, kas izdevās, kas bija grūti un kāds ir nākamais solis.")
                    .font(.subheadline).foregroundStyle(Theme.muted)
            } else {
                ForEach(recap, id: \.self) { p in
                    HStack(alignment: .top, spacing: 10) {
                        Circle().fill(Theme.thread).frame(width: 8, height: 8).padding(.top, 6)
                        (Text(p.label + " ").bold() + Text(p.text))
                            .font(.subheadline).foregroundStyle(Theme.ink)
                    }
                }
            }
            if let errorMessage { ErrorBanner(message: errorMessage) }
            Button { Task { await makeRecap() } } label: {
                HStack {
                    if loading { ProgressView() } else { Image(systemName: "sparkles") }
                    Text(loading ? "Apkopoju…" : (recap.isEmpty ? "Uztaisīt kopsavilkumu" : "Atjaunot kopsavilkumu"))
                }
                .font(.subheadline.weight(.bold))
                .frame(maxWidth: .infinity).frame(height: 44)
                .foregroundStyle(Theme.thread)
                .background(Theme.threadSoft, in: RoundedRectangle(cornerRadius: 14))
            }
            .disabled(loading)
        }
        .card()
    }

    private struct RecapResponse: Decodable { let points: [RecapPoint] }

    private func makeRecap() async {
        let isMonthly = monthly
        let start = isMonthly
            ? (cal.dateInterval(of: .month, for: Date())?.start ?? Date())
            : (cal.date(byAdding: .day, value: -7, to: Date()) ?? Date())
        let periodEntries = entries.filter { $0.date >= start }
        let periodLogs = logs.filter { $0.date >= start }
        guard !periodEntries.isEmpty || !periodLogs.isEmpty else {
            errorMessage = "Šajā periodā vēl nav ierakstu."
            return
        }
        loading = true
        errorMessage = nil
        defer { loading = false }

        let journalText = periodEntries.reversed().map { "[\(LV.format($0.date, "EEEEdMMM"))] \($0.text)" }.joined(separator: "\n")
        let logText = periodLogs.reversed().map { "[\(LV.format($0.date, "dMMM"))] \($0.kind.title): \($0.title) \($0.note)" }.joined(separator: "\n")
        let inProgress = garments.filter { $0.status == .inProgress }.map(\.name).joined(separator: ", ")

        let prompt = """
        Periods: \(isMonthly ? "šis mēnesis" : "pēdējās 7 dienas")

        Žurnāla ieraksti (mani vārdi):
        \(journalText.isEmpty ? "nav" : journalText)

        Kalendāra atzīmes:
        \(logText.isEmpty ? "nav" : logText)

        Šobrīd procesā: \(inProgress.isEmpty ? "nekas" : inProgress)

        Uztaisi kopsavilkumu 3–5 punktos. Katram punktam īss nosaukums ar kolu (piem. "Sašūts:", "Izdevās:", "Grūti:", "Iemācījies:", "Noskaņojums:", "Nākamais solis:") un 1–2 teikumi. Ja kaut kas bija grūti, iedod vienu praktisku šūšanas padomu. Runā ar mani uz "tu", silti, bet bez liekvārdības. Izmanto tikai to, kas ir ierakstos — neizdomā.
        """
        let schema: [String: Any] = [
            "type": "object",
            "properties": [
                "points": [
                    "type": "array",
                    "items": [
                        "type": "object",
                        "properties": ["label": ["type": "string"], "text": ["type": "string"]],
                        "required": ["label", "text"],
                        "additionalProperties": false
                    ]
                ]
            ],
            "required": ["points"],
            "additionalProperties": false
        ]
        do {
            let data = try await ClaudeClient.json(
                system: "Tu esi atbalstoša šūšanas dienasgrāmatas palīdze. Atbildi latviski.",
                content: [ClaudeClient.text(prompt)],
                schema: schema)
            let response = try JSONDecoder().decode(RecapResponse.self, from: data)
            let json = String(data: try JSONEncoder().encode(response.points), encoding: .utf8) ?? ""
            if isMonthly { recapMonthJSON = json } else { recapWeekJSON = json }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Entries

    private var entryList: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !entries.isEmpty {
                Text("Ieraksti").font(.headline).foregroundStyle(Theme.ink)
            }
            ForEach(entries) { e in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(LV.format(e.date, "EEEEdMMM").capitalized).font(.caption.weight(.bold)).foregroundStyle(Theme.ink)
                        Spacer()
                        if e.durationSec > 0 {
                            Label(timeString(e.durationSec), systemImage: "waveform").font(.caption).foregroundStyle(Theme.muted)
                        }
                    }
                    Text(e.text).font(.subheadline).foregroundStyle(Theme.ink.opacity(0.85))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card(padding: 14, radius: 18)
                .contextMenu {
                    Button("Dzēst", role: .destructive) { context.delete(e) }
                }
            }
        }
    }
}
