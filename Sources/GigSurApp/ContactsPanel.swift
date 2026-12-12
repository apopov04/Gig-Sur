import SwiftUI
import GigSurCore

/// Hiring-manager / team-lead contacts for a company, with tools to find more and email them.
struct ContactsPanel: View {
    let company: String
    let companyKey: String
    let title: String
    let url: String
    var jobId: String = ""
    var location: String = ""
    var team: String? = nil
    var reportsTo: String? = nil
    @Environment(AppModel.self) private var model
    @State private var domain = ""
    @State private var name = ""
    @State private var role = ""
    @State private var relation = "hiring manager"
    @State private var email = ""
    @State private var linkedin = ""
    @State private var searching = false

    @State private var showAdd = false

    var body: some View {
        let roles = ContactFinder.targetRoles(for: title)
        let city = ContactFinder.city(location)
        Card(title: "People on the hiring team", trailing: AnyView(
            Menu {
                Section("LinkedIn") {
                    ForEach(roles, id: \.self) { r in
                        Button(r) { model.open(ContactFinder.linkedInSearch(company: company, title: title, team: team, location: location, role: r)) }
                    }
                }
                Button("Google") { model.open(ContactFinder.googleSearch(company: company, title: title, team: team, location: location)) }
                Button("Company Team Page") { model.open(ContactFinder.teamPageSearch(company: company, team: team)) }
                if !model.config.hunterApiKey.isEmpty {
                    Button("Emails via hunter.io") {
                        Task { await model.findWithHunter(company: company, companyKey: companyKey, title: title) }
                    }
                }
                Divider()
                Button("Add Someone…") { showAdd = true }
            } label: { Label("Find", systemImage: "magnifyingglass") }
            .menuStyle(.borderlessButton).fixedSize()
            .popover(isPresented: $showAdd, arrowEdge: .bottom) { addForm }
        )) {
            let facts = [team.map { "\($0) team" }, city.isEmpty ? nil : city, reportsTo.map { "reports to \($0)" }].compactMap { $0 }
            if !facts.isEmpty {
                Text(facts.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
            }
            let all = model.contacts(companyKey)
            let job = jobId.isEmpty ? nil : model.store.job(id: jobId)
            let mine = job.map { model.store.teamContacts(for: $0) } ?? all.filter { $0.isOnHiringTeam }
            let others = all.filter { c in !mine.contains(c) }
            ForEach(mine) { c in ContactRow(contact: c, company: company, title: title, url: url) }
            if mine.isEmpty {
                Text("No one yet. Use Find to look for the manager or a senior engineer on this team.")
                    .font(.caption).foregroundStyle(.tertiary)
            }
            if !others.isEmpty {
                DisclosureGroup("Elsewhere at \(company) (\(others.count))") {
                    ForEach(others) { c in ContactRow(contact: c, company: company, title: title, url: url) }
                }
                .font(.caption)
            }
        }
        .onAppear { domain = model.domain(companyKey) }
        .onChange(of: companyKey) { domain = model.domain(companyKey) }
    }

    private var addForm: some View {
        Form {
            TextField("Name", text: $name)
            TextField("Title", text: $role, prompt: Text("Engineering Manager"))
            Picker("On the team as", selection: $relation) {
                Text("Hiring manager").tag("hiring manager")
                Text("Team lead").tag("team lead")
                Text("Senior engineer").tag("senior engineer")
                Text("Other").tag("other")
            }
            TextField("Email", text: $email, prompt: Text("Leave empty to guess"))
            TextField("LinkedIn", text: $linkedin, prompt: Text("https://linkedin.com/in/…"))
            TextField("Email domain", text: $domain, prompt: Text("company.com"))
                .onSubmit { model.setDomain(company: company, domain) }
            HStack {
                Spacer()
                Button("Cancel") { showAdd = false }
                Button("Add") { add(); showAdd = false }
                    .buttonStyle(.borderedProminent)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .controlSize(.small)
        .padding(14)
        .frame(width: 320)
    }

    private func add() {
        let n = name.trimmingCharacters(in: .whitespaces)
        var e = email.trimmingCharacters(in: .whitespaces)
        var source = "manual"
        if domain != model.domain(companyKey) { model.setDomain(company: company, domain) }
        if e.isEmpty, let g = ContactFinder.guessEmails(name: n, domain: domain).first {
            e = g; source = "guess"
        }
        if e.isEmpty, !model.config.hunterApiKey.isEmpty {
            // Ask Hunter for this specific person.
            let key = model.config.hunterApiKey, d = domain, comp = company
            Task {
                let f = try? await ContactFinder.hunterEmailFinder(name: n, domain: d, company: comp, apiKey: key)
                model.addContact(company: comp, name: n, role: role, email: f?.email ?? "", linkedin: linkedin, source: f == nil ? "manual" : "hunter", jobId: jobId, relation: relation)
                clear()
            }
            return
        }
        model.addContact(company: company, name: n, role: role, email: e, linkedin: linkedin, source: source, jobId: jobId, relation: relation)
        clear()
    }

    private func clear() { name = ""; role = ""; email = ""; linkedin = "" }
}

struct ContactRow: View {
    let contact: Contact
    let company: String
    let title: String
    let url: String
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Text(contact.name.isEmpty ? "(no name)" : contact.name).font(.callout.weight(.medium))
                if !contact.relation.isEmpty && contact.relation != "other" { RelationTag(relation: contact.relation) }
                if contact.confidence == "low" {
                    Text("unverified").font(.caption2.weight(.medium)).foregroundStyle(.orange)
                        .help("Couldn't confirm they're on this team — check their LinkedIn before reaching out")
                }
                Spacer()
                Menu {
                    if !contact.email.isEmpty { Button("Copy Email") { model.copy(contact.email) } }
                    if !contact.linkedin.isEmpty { Button("Open LinkedIn") { model.open(contact.linkedin) } }
                    else { Button("Find on LinkedIn") { model.open(URL(string: "https://www.linkedin.com/search/results/people/?keywords=" + "\(contact.name) \(company)".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)!)!) } }
                    ForEach(contact.evidence.split(whereSeparator: { " ,;\n".contains($0) }).map(String.init).filter { $0.hasPrefix("http") }.prefix(3), id: \.self) { u in
                        Button("Source: " + (URL(string: u)?.host ?? u)) { model.open(u) }
                    }
                    let guesses = ContactFinder.guessEmails(name: contact.name, domain: model.domain(contact.companyKey))
                    if !guesses.isEmpty {
                        Menu("Other email guesses") {
                            ForEach(guesses, id: \.self) { g in Button(g) { model.copy(g) } }
                        }
                    }
                    Divider()
                    Button("Delete", role: .destructive) { model.deleteContact(contact) }
                } label: { Image(systemName: "ellipsis") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            }
            if !contact.role.isEmpty { Text(contact.role).font(.caption).foregroundStyle(.secondary) }
            let co = model.companies[contact.companyKey]
            let likely = contact.email.isEmpty ? co.flatMap { ContactFinder.email(name: contact.name, domain: $0.domain, pattern: $0.emailPattern) } : nil
            if let addr = contact.email.isEmpty ? likely : contact.email {
                HStack(spacing: 6) {
                    Text(addr).font(.caption.monospaced()).textSelection(.enabled).foregroundStyle(.secondary)
                    if likely != nil {
                        Text(co?.patternConfidence == "low" ? "guess" : "likely").font(.caption2.weight(.medium)).foregroundStyle(.orange)
                            .help("Built from \(contact.company)'s email format (\(co?.emailPattern ?? "")@\(co?.domain ?? ""))\(co?.patternConfidence.isEmpty == false ? ", \(co!.patternConfidence) confidence" : ""). Not confirmed for this person.")
                    }
                    Spacer()
                    HoverIconButton(systemName: "envelope", color: .accentColor, help: "Write an email") {
                        var c = contact; c.email = addr
                        if let u = model.emailURL(contact: c, company: company, title: title, url: url) { model.open(u) }
                    }
                }
            }
            if !contact.linkedin.isEmpty {
                Button { model.open(contact.linkedin) } label: {
                    Label("LinkedIn", systemImage: "link").font(.caption)
                }
                .buttonStyle(.link)
            }
            if !contact.notes.isEmpty { Text(contact.notes).font(.caption2).foregroundStyle(.tertiary) }
        }
        .padding(.vertical, 4)
        .overlay(alignment: .top) { Divider() }
    }
}

struct SourceTag: View {
    let source: String
    var body: some View {
        let (label, color): (String, Color) = switch source {
        case "guess": ("guessed email", .orange)
        case "hunter": ("hunter.io", .green)
        case "claude", "agent": ("found by AI", .blue)
        default: ("manual", .secondary)
        }
        Text(label)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 5).padding(.vertical, 1)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
    }
}

struct RelationTag: View {
    let relation: String
    var body: some View {
        let label = switch relation { case "hiring manager": "Hiring manager"; case "team lead": "Team lead"; default: "Senior engineer" }
        Text(label)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 5).padding(.vertical, 1)
            .background(Color.purple.opacity(0.15), in: Capsule())
            .foregroundStyle(.purple)
    }
}
