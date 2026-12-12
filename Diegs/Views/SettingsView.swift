import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("monthlyGoal") private var goal = 4

    @State private var key = ""
    @State private var hasKey = Keychain.apiKey != nil
    @State private var testing = false
    @State private var testResult: String?
    @State private var testOK = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper("\(goal) tērpi mēnesī", value: $goal, in: 1...12)
                } header: {
                    Text("Mērķis")
                } footer: {
                    Text("4 tērpi mēnesī = viens tērps nedēļā.")
                }

                Section {
                    if hasKey {
                        Label("Atslēga ir saglabāta šajā telefonā", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(Theme.sage)
                        Button {
                            Task { await test() }
                        } label: {
                            HStack {
                                Text("Pārbaudīt savienojumu")
                                if testing { Spacer(); ProgressView() }
                            }
                        }
                        .disabled(testing)
                        if let testResult {
                            Text(testResult).font(.footnote).foregroundStyle(testOK ? Theme.sage : Theme.thread)
                        }
                        Button("Dzēst atslēgu", role: .destructive) {
                            Keychain.apiKey = nil
                            hasKey = false
                            testResult = nil
                        }
                    } else {
                        SecureField("sk-ant-…", text: $key)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button("Saglabāt atslēgu") {
                            Keychain.apiKey = key
                            key = ""
                            hasKey = Keychain.apiKey != nil
                        }
                        .disabled(key.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                } header: {
                    Text("Claude API atslēga")
                } footer: {
                    Text("Vajadzīga AI idejām, auduma atpazīšanai un kopsavilkumiem. Izveido to console.anthropic.com → API Keys. Atslēga glabājas tikai šī iPhone drošajā atmiņā (Keychain) un tiek sūtīta tikai uz api.anthropic.com. AI maksā pēc lietojuma.")
                }

                Section("Par aplikāciju") {
                    LabeledContent("Versija", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                    LabeledContent("AI modelis", value: ClaudeClient.model)
                }
            }
            .navigationTitle("Iestatījumi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Gatavs") { dismiss() } }
            }
        }
    }

    private func test() async {
        testing = true
        defer { testing = false }
        do {
            try await ClaudeClient.ping()
            testOK = true
            testResult = "Savienojums strādā!"
        } catch {
            testOK = false
            testResult = error.localizedDescription
        }
    }
}
