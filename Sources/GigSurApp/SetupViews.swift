import SwiftUI
import UniformTypeIdentifiers
import GigSurCore

/// About you: used to rate every job from Terrible to Excellent.
struct ProfileView: View {
    @Environment(AppModel.self) private var model
    @State private var p = Profile()
    @State private var languages = ""
    @State private var newSkill = ""
    @State private var dirty = false
    @State private var error: String?

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Profile", subtitle: "Every job is rated against this") {
                if model.rescoring { ProgressView().controlSize(.small) }
                Button("Save") { save() }
                    .buttonStyle(.borderedProminent)
                    .disabled(!dirty)
                    .keyboardShortcut("s", modifiers: .command)
            }
            Form {
                Section {
                    CVGrid(profile: $p, onChange: { save() }, error: $error)
                } header: { Text("CVs") } footer: {
                    Text("Drop a PDF on a box or click it. Each job shows which CV to send, ready to drag into the form.")
                }
                skillsSection
                projectsSection
                CoverTemplatesSection()
                Section("Background") {
                    LabeledContent("Professional experience") {
                        Stepper(p.yearsExperience == 0 ? "None yet" : String(format: p.yearsExperience == p.yearsExperience.rounded() ? "%.0f yrs" : "%.1f yrs", p.yearsExperience),
                                value: $p.yearsExperience, in: 0...20, step: 0.5).monospacedDigit()
                    }
                    Picker("Highest degree", selection: $p.education) {
                        Text("No degree").tag("none")
                        Text("Bachelor's").tag("bachelor")
                        Text("Master's").tag("master")
                        Text("PhD").tag("phd")
                    }
                    Toggle("Currently a student", isOn: $p.stillStudying)
                }
                Section {
                    ForEach(p.languages, id: \.self) { lang in
                        Picker(lang, selection: levelBinding(lang)) {
                            ForEach(LangLevel.allCases) { Text($0.label).tag($0) }
                        }
                        .contextMenu { Button("Remove \(lang)", role: .destructive) { removeLanguage(lang) } }
                    }
                    TextField("Add a language", text: $languages, prompt: Text("Add a language, e.g. Dutch"))
                        .onSubmit { addLanguage() }
                } header: { Text("Languages") } footer: {
                    Text("Jobs asking for one level above yours count as a stretch; two or more levels above are hidden. Right-click a language to remove it.")
                }
                Section {
                    Toggle("EU (Spain, Netherlands) — no visa needed", isOn: $p.authorizedEU)
                    Toggle("US — no sponsorship needed", isOn: $p.authorizedUS)
                } header: { Text("Work authorization") } footer: {
                    Text("“No sponsorship” US jobs are rated down if you need a visa.")
                }
                Section {
                    TextEditor(text: $p.cvText)
                        .font(.callout)
                        .frame(minHeight: 90)
                } header: { Text("Anything else (optional)") } footer: {
                    Text("Courses, hackathons, coursework, tools — any skills mentioned here count too.")
                }
            }
            .formStyle(.grouped)
            .toggleStyle(.switch)
            .onChange(of: p) { dirty = true }
            .onChange(of: languages) { dirty = true }
        }
        .toolbar(removing: .title)
        .onAppear(perform: load)
        .alert("Couldn't add that CV", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
    }

    // MARK: skills

    private var skillsSection: some View {
        Section {
            if !p.skills.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(p.skills, id: \.self) { sk in
                        TokenChip(text: sk) { p.skills.removeAll { $0 == sk } }
                    }
                }
                .padding(.vertical, 2)
            }
            HStack {
                TextField("Add skills", text: $newSkill, prompt: Text("Type a skill and press Return — or paste a comma-separated list"))
                    .onSubmit(addSkills)
                Button("Add", action: addSkills).disabled(newSkill.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            let suggestions = p.suggestedSkills.filter { s in !p.skills.contains { $0.lowercased() == s } }
            if !suggestions.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Found in your CVs and projects").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button("Add all") { p.skills += suggestions }.font(.caption).buttonStyle(.link)
                    }
                    FlowLayout(spacing: 6) {
                        ForEach(suggestions, id: \.self) { sk in
                            Button { p.skills.append(sk) } label: {
                                Label(sk, systemImage: "plus").font(.caption)
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(Capsule().strokeBorder(Color.secondary.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [3])))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        } header: {
            HStack { Text("Skills"); Spacer(); Text("\(p.allSkills.count) counted").font(.caption).foregroundStyle(.secondary) }
        } footer: {
            Text("Matched against each job's requirements.")
        }
    }

    private func addSkills() {
        for s in splitList(newSkill) where !p.skills.contains(where: { $0.lowercased() == s.lowercased() }) { p.skills.append(s) }
        newSkill = ""
    }

    // MARK: projects

    private var projectsSection: some View {
        Section {
            ForEach($p.projects) { $proj in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        TextField("Project name", text: $proj.name, prompt: Text("Project name")).font(.headline).textFieldStyle(.plain).labelsHidden()
                        Spacer()
                        HoverIconButton(systemName: "trash", color: .red, help: "Remove project", size: 18) {
                            p.projects.removeAll { $0.id == proj.id }
                        }
                    }
                    TextField("Tech", text: $proj.tech, prompt: Text("Tech used, comma-separated: Python, ROS, STM32, React…"))
                        .textFieldStyle(.roundedBorder).labelsHidden()
                    TextField("What you did", text: $proj.details, prompt: Text("What it does, your part, results"), axis: .vertical)
                        .lineLimit(2...6)
                        .textFieldStyle(.roundedBorder).labelsHidden()
                }
                .padding(.vertical, 4)
            }
            Button { p.projects.append(Project()) } label: { Label("Add Project", systemImage: "plus") }
                .buttonStyle(.borderless).controlSize(.small)
        } header: { Text("Projects") } footer: {
            Text("Their tech counts as skills you have.")
        }
    }

    private func levelBinding(_ lang: String) -> Binding<LangLevel> {
        Binding(get: { p.level(lang) ?? .b2 },
                set: { p.languageLevels[lang.lowercased()] = $0.code; dirty = true })
    }

    private func addLanguage() {
        let l = languages.trimmingCharacters(in: .whitespaces).capitalized
        guard !l.isEmpty, !p.languages.contains(where: { $0.lowercased() == l.lowercased() }) else { languages = ""; return }
        p.languages.append(l); p.languageLevels[l.lowercased()] = LangLevel.b2.code
        languages = ""; dirty = true
    }

    private func removeLanguage(_ l: String) {
        p.languages.removeAll { $0 == l }; p.languageLevels[l.lowercased()] = nil; dirty = true
    }

    private func load() {
        p = model.config.profile
        languages = ""
        DispatchQueue.main.async { dirty = false }
    }

    private func save() {
        var c = model.config
        var np = p
        np.projects = np.projects.filter { !($0.name.isEmpty && $0.tech.isEmpty && $0.details.isEmpty) }
        c.profile = np
        model.saveConfig(c, rescore: true)
        dirty = false
    }
}

/// 2×3 grid: full-time / internship × Spain / Netherlands / US.
struct CVGrid: View {
    @Binding var profile: Profile
    let onChange: () -> Void
    @Binding var error: String?

    var body: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 6) {
            GridRow {
                Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                ForEach(CVSlot.markets, id: \.self) { m in
                    Text(CVSlot.marketLabel(m)).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
            }
            ForEach([false, true], id: \.self) { intern in
                GridRow {
                    Text(intern ? "Internship" : "Full-time").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        .gridColumnAlignment(.trailing)
                    ForEach(CVSlot.markets, id: \.self) { m in
                        let slot = CVSlot.slot(intern: intern, market: m)
                        CVSlotBox(slot: slot, file: profile.cvFiles[slot.rawValue],
                                  onPick: { url in add(url, slot) },
                                  onRemove: { CVLibrary.remove(slot); profile.cvFiles[slot.rawValue] = nil; onChange() })
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func add(_ url: URL, _ slot: CVSlot) {
        do {
            profile.cvFiles[slot.rawValue] = try CVLibrary.importPDF(from: url, into: slot)
            onChange()
        } catch { self.error = "\(error)" }
    }
}

struct CVSlotBox: View {
    let slot: CVSlot
    let file: CVFile?
    let onPick: (URL) -> Void
    let onRemove: () -> Void
    @State private var importing = false
    @State private var targeted = false
    @State private var hovering = false

    var body: some View {
        Group {
            if let file {
                HStack(spacing: 6) {
                    Image(systemName: "doc.richtext.fill").foregroundStyle(.red.opacity(0.85))
                    Text(file.name).font(.caption).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    if hovering {
                        HoverIconButton(systemName: "eye", color: .accentColor, help: "Open", size: 18) { NSWorkspace.shared.open(CVLibrary.pdfURL(slot)) }
                        HoverIconButton(systemName: "arrow.triangle.2.circlepath", color: .accentColor, help: "Replace", size: 18) { importing = true }
                        HoverIconButton(systemName: "trash", color: .red, help: "Remove", size: 18, action: onRemove)
                    }
                }
                .padding(.horizontal, 8)
                .onDrag { NSItemProvider(contentsOf: CVLibrary.pdfURL(slot)) ?? NSItemProvider() }
                .help("Added \(shortDate(file.added)). Drag it into an application form.")
            } else {
                HStack(spacing: 4) {
                    Image(systemName: "plus").imageScale(.small)
                    Text("Add PDF")
                }
                .font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture { importing = true }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 32, maxHeight: 32)
        .background(RoundedRectangle(cornerRadius: 7).fill(targeted ? Color.accentColor.opacity(0.15) : Color.secondary.opacity(hovering && file == nil ? 0.1 : 0.05)))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(targeted ? Color.accentColor : Color.secondary.opacity(0.3),
                                                                style: StrokeStyle(lineWidth: 1, dash: file == nil ? [4] : [])))
        .onHover { hovering = $0 }
        .dropDestination(for: URL.self) { urls, _ in
            guard let u = urls.first(where: { $0.pathExtension.lowercased() == "pdf" }) else { return false }
            onPick(u); return true
        } isTargeted: { targeted = $0 }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf]) { r in
            if case .success(let u) = r { onPick(u) }
        }
    }
}

struct TokenChip: View {
    let text: String
    let onRemove: () -> Void
    @State private var hovering = false
    var body: some View {
        HStack(spacing: 4) {
            Text(text)
            Button(action: onRemove) { Image(systemName: "xmark").font(.caption2.weight(.bold)) }
                .buttonStyle(.plain)
                .foregroundStyle(hovering ? Color.red : Color.secondary)
        }
        .font(.callout)
        .padding(.leading, 9).padding(.trailing, 7).padding(.vertical, 3)
        .background(Capsule().fill(Color.accentColor.opacity(0.15)))
        .onHover { hovering = $0 }
    }
}

/// Wraps children onto new lines.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 600
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, maxX: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > width { x = 0; y += row + spacing; row = 0 }
            x += s.width + spacing; row = max(row, s.height); maxX = max(maxX, x)
        }
        return CGSize(width: min(maxX, width), height: y + row)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > bounds.minX && x + s.width > bounds.maxX { x = bounds.minX; y += row + spacing; row = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing; row = max(row, s.height)
        }
    }
}



/// The reusable parts of every cover letter. Saves as you type.
struct CoverTemplatesSection: View {
    @Environment(AppModel.self) private var model
    @State private var type: CoverType = .software

    var body: some View {
        @Bindable var m = model
        Section {
            TextField("Your name", text: $m.cover.name)
            Picker("Body for", selection: $type) {
                ForEach(CoverType.allCases) { Text($0.label).tag($0) }
            }
            TextEditor(text: Binding(get: { model.cover.body(type) }, set: { model.cover.bodies[type.rawValue] = $0 }))
                .font(.callout).frame(minHeight: 150)
            TextField("Closing", text: $m.cover.closing, axis: .vertical).lineLimit(2...4)
        } header: { Text("Cover letter") } footer: {
            Text("One body per job type; each job only needs its opening. Placeholders: {company} {title} {team} {city}. Letters are addressed to the hiring manager when one was found.")
        }
        .onChange(of: model.cover) { _, _ in model.saveCover() }
    }
}
