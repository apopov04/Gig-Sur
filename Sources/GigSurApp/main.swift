import SwiftUI
import AppKit
import GigSurCore

enum SidebarItem: String, Hashable, CaseIterable {
    case fresh, saved, applications, answers, profile
}

struct GigSurApp: App {
    @State private var model = AppModel()

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        WindowGroup("Gig Sur") {
            ContentView()
                .environment(model)
                .frame(minWidth: 980, minHeight: 600)
        }
        .defaultSize(width: 1360, height: 840)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Fetch New Jobs") { Task { await model.refresh() } }
                    .keyboardShortcut("r", modifiers: .command)
                    .disabled(model.fetching)
                Button("Import Applications…") {
                    let panel = NSOpenPanel()
                    panel.allowedContentTypes = [.json]
                    panel.message = "Choose the applications file (for example the one ChatGPT made from your email)"
                    if panel.runModal() == .OK, let u = panel.url {
                        // Import a copy, so the chosen file stays where it is.
                        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(u.lastPathComponent)
                        try? FileManager.default.removeItem(at: tmp)
                        try? FileManager.default.copyItem(at: u, to: tmp)
                        model.importApplications(from: tmp)
                    }
                }
                .keyboardShortcut("i", modifiers: [.command, .shift])
            }
        }

        Settings {
            SettingsView()
                .environment(model)
        }
    }
}

struct ContentView: View {
    @Environment(AppModel.self) private var model
    // Debug: GIGSUR_PAGE=applications (etc.) opens on that page, for README screenshots.
    @State private var selection: SidebarItem? =
        SidebarItem(rawValue: ProcessInfo.processInfo.environment["GIGSUR_PAGE"] ?? "") ?? .fresh

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Label("Jobs", systemImage: "sparkles")
                    .badge(model.freshCount24h)
                    .tag(SidebarItem.fresh)
                Label("Saved", systemImage: "star")
                    .tag(SidebarItem.saved)
                Label("Applied", systemImage: "paperplane")
                    .tag(SidebarItem.applications)
                Label("Answers", systemImage: "text.bubble")
                    .tag(SidebarItem.answers)
                Label("Profile", systemImage: "person.crop.circle")
                    .tag(SidebarItem.profile)
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210)
            .toolbar(removing: .sidebarToggle)
            .safeAreaInset(edge: .bottom) { FetchFooter().environment(model).padding(.horizontal, 10).padding(.vertical, 8) }
        } detail: {
            Group {
            switch selection ?? .fresh {
            case .fresh: ProspectsView(savedOnly: false).id("fresh")
            case .saved: ProspectsView(savedOnly: true).id("saved")
            case .applications: ApplicationsView()
            case .answers: AnswersView()
            case .profile: ProfileView()
            }
            }
            .environment(model)
        }
        .overlay(alignment: .bottom) {
            if let t = model.toast {
                Text(t)
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
                    .shadow(radius: 4, y: 2)
                    .padding(.bottom, 18)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: model.toast)
        .onAppear {
            if ProcessInfo.processInfo.environment["GIGSUR_PAGE"] != nil { NSApp.activate(ignoringOtherApps: true) }
        }
        .task {
            // Debug: GIGSUR_SNAPSHOT=/some/dir writes a PNG of each screen, then quits.
            guard let dir = ProcessInfo.processInfo.environment["GIGSUR_SNAPSHOT"] else { return }
            for item in SidebarItem.allCases {
                selection = item
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                snapshotWindow(to: "\(dir)/\(item.rawValue).png")
            }
            // Inspector panels rendered on their own (window snapshots can't draw glass materials).
            let want = ProcessInfo.processInfo.environment["GIGSUR_SNAPSHOT_JOB"]
            if let j = model.jobs.first(where: { $0.id == want }) ?? model.jobs.first(where: { !model.contacts($0.companyKey).isEmpty }) ?? model.jobs.first {
                renderView(JobInspector(job: j, onApply: {}).environment(model), to: "\(dir)/job-inspector.png")
            }
            if let a = model.applications.first {
                renderView(ApplicationInspector(app: a).environment(model), to: "\(dir)/app-inspector.png")
            }
            NSApp.terminate(nil)
        }
    }
}

@MainActor func renderView<V: View>(_ v: V, to path: String) {
    let host = NSHostingView(rootView: v.frame(width: 340, height: 1900).background(Color(nsColor: .windowBackgroundColor)))
    host.frame = NSRect(x: 0, y: 0, width: 340, height: 1900)
    host.layoutSubtreeIfNeeded()
    guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
    host.cacheDisplay(in: host.bounds, to: rep)
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
}

@MainActor func snapshotWindow(to path: String) {
    guard let w = NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil }),
          let v = w.contentView?.superview ?? w.contentView,
          let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
    v.cacheDisplay(in: v.bounds, to: rep)
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
}

struct FetchFooter: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // The coastline: swells roll in while jobs are being fetched.
            HStack(alignment: .center, spacing: 10) {
                CoastView(rolling: model.fetching)
                    .frame(height: 34)
                Text("Gig Sur")
                    .font(.system(.headline, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
                Spacer(minLength: 0)
            }
            .help(model.fetching ? "Fetching new jobs…" : "Gig Sur")
            HStack(spacing: 6) {
                if model.fetching {
                    VStack(alignment: .leading, spacing: 2) {
                        ProgressView(value: model.fetchProgress).controlSize(.small).tint(Coast.sea)
                        Text(model.fetchStatus).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                } else {
                    HoverIconButton(systemName: "arrow.clockwise", color: .accentColor,
                                    help: "Fetch new jobs now (⌘R). Also runs every 3 hours, 7:00–22:00.") {
                        Task { await model.refresh() }
                    }
                    Text(model.lastFetch.map { "Updated \(ago($0)) ago" } ?? "Never fetched")
                        .font(.caption).foregroundStyle(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.85)
                        .help(model.lastSummary)
                    Spacer()
                }
            }
        }
    }
}

GigSurApp.main()
