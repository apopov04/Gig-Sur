import SwiftUI
import GigSurCore

extension AppStatus {
    var color: Color {
        switch self {
        case .applied: return .blue
        case .assessment: return .purple
        case .interviewing: return .orange
        case .offer: return .green
        case .rejected: return .red
        case .ghosted: return .gray
        case .withdrawn: return .brown
        }
    }
    var icon: String {
        switch self {
        case .applied: return "paperplane"
        case .assessment: return "checklist"
        case .interviewing: return "person.2.wave.2"
        case .offer: return "party.popper"
        case .rejected: return "xmark.circle"
        case .ghosted: return "moon.zzz"
        case .withdrawn: return "arrow.uturn.backward"
        }
    }
}

struct ApplicationsView: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""
    @State private var statusFilter: AppStatus?
    @State private var selection: Application.ID?
    @State private var sortOrder = [KeyPathComparator(\Application.appliedAt, order: .reverse)]
    @State private var showAdd = false

    private var rows: [Application] {
        var a = model.applications
        if let s = statusFilter { a = a.filter { $0.status == s.rawValue } }
        let terms = search.lowercased().split(separator: " ")
        if !terms.isEmpty {
            a = a.filter { x in
                let hay = "\(x.company) \(x.title) \(x.status) \(x.notes)".lowercased()
                return terms.allSatisfy { hay.contains($0) }
            }
        }
        return a.sorted(using: sortOrder)
    }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Applied", subtitle: "\(rows.count)") {
                HoverIconButton(systemName: "plus", color: .accentColor, help: "Log an application you made elsewhere") { showAdd = true }
                ExpandingSearch(text: $search, prompt: "Company, role, notes…")
            } filters: {
                StatusStrip(filter: $statusFilter)
            }
            Table(rows, selection: $selection, sortOrder: $sortOrder) {
                TableColumn("Applied", value: \.appliedAt) { a in
                    Text(shortDate(a.appliedAt)).monospacedDigit().foregroundStyle(.secondary)
                }
                .width(min: 50, ideal: 64, max: 80)
                TableColumn("Company", value: \.company) { a in
                    HStack(spacing: 6) {
                        Text(a.company).fontWeight(.semibold).lineLimit(1)
                        if let u = model.usage[a.companyKey], u.max != nil { LimitBadge(usage: u) }
                    }
                }
                .width(min: 120, ideal: 170)
                TableColumn("Role", value: \.title) { a in
                    Text(a.title).lineLimit(1).help(a.title)
                }
                .width(min: 200, ideal: 360)
                TableColumn("Status", value: \.status) { a in
                    StatusMenu(app: a).environment(model)
                }
                .width(min: 120, ideal: 130)
                TableColumn("Updated", value: \.statusUpdatedAt) { a in
                    Text("\(ago(a.statusUpdatedAt))\(["me", ""].contains(a.updatedBy) ? "" : " · \(a.updatedBy)")")
                        .font(.caption).foregroundStyle(.secondary)
                        .help("Last status change \(a.statusUpdatedAt.formatted()) by \(a.updatedBy)")
                }
                .width(min: 60, ideal: 90)
            }
            .contextMenu(forSelectionType: Application.ID.self) { ids in
                if let id = ids.first, let a = model.applications.first(where: { $0.id == id }) {
                    Menu("Set Status") {
                        ForEach(AppStatus.allCases) { s in Button(s.label) { model.setStatus(a, s) } }
                    }
                    if !a.url.isEmpty { Button("Open Posting") { model.open(a.url) } }
                    Divider()
                    Button("Didn’t Apply — Remove", role: .destructive) { model.deleteApplication(a) }
                }
            } primaryAction: { ids in
                if let id = ids.first, let a = model.applications.first(where: { $0.id == id }) { model.open(a.url) }
            }
        }
        .toolbar(removing: .title)
        .inspector(isPresented: .constant(true)) {
            Group {
                if let id = selection, let a = model.applications.first(where: { $0.id == id }) {
                    ApplicationInspector(app: a).id(a.id)
                } else {
                    ContentUnavailableView("Select an application", systemImage: "tray.full",
                                           description: Text("Statuses can also be updated by Claude or ChatGPT from your email — see AGENTS.md."))
                }
            }
            .detailsColumnWidth()
            .environment(model)
        }
        .overlay {
            if model.applications.isEmpty {
                ContentUnavailableView("No applications yet", systemImage: "paperplane",
                                       description: Text("Hit Apply on a prospect, or add one with +."))
            }
        }
        .onAppear { if selection == nil { selection = rows.first?.id } }
        .sheet(isPresented: $showAdd) { AddApplicationSheet().environment(model) }
    }
}

struct StatusStrip: View {
    @Binding var filter: AppStatus?
    @Environment(AppModel.self) private var model

    var body: some View {
        let counts = Dictionary(grouping: model.applications, by: \.status).mapValues(\.count)
        HStack(spacing: 5) {
            chip(label: "All", count: model.applications.count, color: .accentColor, selected: filter == nil) { filter = nil }
            ForEach(AppStatus.allCases.filter { (counts[$0.rawValue] ?? 0) > 0 || filter == $0 }) { s in
                chip(label: s.label, count: counts[s.rawValue] ?? 0, color: s.color, selected: filter == s) {
                    filter = filter == s ? nil : s
                }
            }
        }
    }

    private func chip(label: String, count: Int, color: Color, selected: Bool, action: @escaping () -> Void) -> some View {
        Chip(label: label, count: count, selected: selected, color: color, action: action)
    }
}

struct StatusMenu: View {
    let app: Application
    @Environment(AppModel.self) private var model

    var body: some View {
        let s = AppStatus(rawValue: app.status) ?? .applied
        Menu {
            ForEach(AppStatus.allCases) { st in
                Button { model.setStatus(app, st) } label: { Label(st.label, systemImage: st.icon) }
            }
        } label: {
            Label(s.label, systemImage: s.icon).foregroundStyle(s.color).font(.callout)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }
}

struct ApplicationInspector: View {
    let app: Application
    @Environment(AppModel.self) private var model
    @State private var notes = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.company).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    Text(app.title).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    Text(([app.location] + ["Applied \(app.appliedAt.formatted(date: .abbreviated, time: .omitted))"]).filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
                HStack(spacing: 6) {
                    StatusMenu(app: app)
                    Spacer()
                    if !app.url.isEmpty {
                        HoverIconButton(systemName: "safari", color: .accentColor, help: "Open posting") { model.open(app.url) }
                    }
                }

                Card(title: "Notes") {
                    TextEditor(text: $notes)
                        .font(.callout)
                        .frame(minHeight: 70)
                        .scrollContentBackground(.hidden)
                        .onChange(of: notes) { model.saveNotes(app.id, notes) }
                }

                Card(title: "History") {
                    ForEach(model.store.events(appId: app.id)) { e in
                        HStack(alignment: .firstTextBaseline) {
                            let s = AppStatus(rawValue: e.status)
                            Image(systemName: s?.icon ?? "circle").foregroundStyle(s?.color ?? .secondary).frame(width: 16)
                            VStack(alignment: .leading) {
                                Text("\(e.status.capitalized)\(e.note.isEmpty ? "" : " — \(e.note)")").font(.callout)
                                Text(([e.at.formatted(date: .abbreviated, time: .shortened)] + [e.source].filter { !$0.isEmpty }).joined(separator: " · "))
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                let j = app.jobId.flatMap { model.store.job(id: $0) }
                ContactsPanel(company: app.company, companyKey: app.companyKey, title: app.title, url: app.url, jobId: app.jobId ?? "",
                              location: app.location, team: j?.analysis?.team, reportsTo: j?.analysis?.reportsTo)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear { notes = app.notes }
    }
}

struct AddApplicationSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var company = ""
    @State private var title = ""
    @State private var url = ""
    @State private var date = Date()
    @State private var status: AppStatus = .applied

    var body: some View {
        Form {
            TextField("Company", text: $company)
            TextField("Role", text: $title)
            TextField("Link", text: $url)
            DatePicker("Applied", selection: $date, displayedComponents: .date)
            Picker("Status", selection: $status) {
                ForEach(AppStatus.allCases) { Text($0.label).tag($0) }
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Add") {
                    model.addApplication(company: company, title: title, url: url, date: date, status: status)
                    dismiss()
                }
                .disabled(company.isEmpty || title.isEmpty)
            }
        }
    }
}
