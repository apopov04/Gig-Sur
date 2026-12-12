import SwiftUI
import GigSurCore

/// ⌘, window: contact-finding and email template. (Profile and search live in the main window.)
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var draft = Config.default
    @State private var saved = false

    var body: some View {
        Form {
            Section {
                SecureField("hunter.io API key (optional)", text: $draft.hunterApiKey)
                Link("Get a free key (25 searches/month)", destination: URL(string: "https://hunter.io/api-keys")!)
                    .font(.caption)
            } header: { Text("Finding emails") } footer: {
                Text("Without a key, the app guesses emails from common patterns (first.last@company.com) and marks them “guessed”.")
            }
            Section {
                TextField("Subject", text: $draft.emailSubject)
                TextEditor(text: $draft.emailBody).frame(minHeight: 160).font(.body)
            } header: { Text("Outreach email template") } footer: {
                Text("Placeholders: {first} {name} {company} {title} {url}")
            }
            Section("Data") {
                HStack {
                    Button("Show Data Folder") { NSWorkspace.shared.open(Paths.home) }
                    Button("Fetch Log") { NSWorkspace.shared.open(Paths.log) }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 560, height: 520)
        .safeAreaInset(edge: .bottom) {
            HStack {
                if saved { Text("Saved").foregroundStyle(.secondary) }
                Spacer()
                Button("Save") {
                    var c = model.config
                    c.hunterApiKey = draft.hunterApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
                    c.emailSubject = draft.emailSubject
                    c.emailBody = draft.emailBody
                    model.saveConfig(c)
                    saved = true
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut("s", modifiers: .command)
            }
            .padding()
        }
        .onAppear { draft = model.config }
    }
}
