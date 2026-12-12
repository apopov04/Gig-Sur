import SwiftUI
import GigSurCore

/// Solid header bar at the top of each page (content never scrolls underneath it).
struct PageHeader<Controls: View, Filters: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var controls: Controls
    @ViewBuilder var filters: Filters

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(title).font(.title3.weight(.semibold))
                    Text(subtitle).font(.callout).foregroundStyle(.secondary).monospacedDigit()
                }
                .layoutPriority(1)
                // Filters sit in the header row, right of the title, so they never push the content down.
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) { filters }.padding(.leading, 6)
                }
                .scrollBounceBehavior(.basedOnSize)
                Spacer(minLength: 12)
                HStack(spacing: 6) { controls }
                    .controlSize(.small)
            }
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(height: 38)
            Divider()
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

extension PageHeader where Filters == EmptyView {
    init(title: String, subtitle: String, @ViewBuilder controls: () -> Controls) {
        self.title = title; self.subtitle = subtitle; self.controls = controls(); self.filters = EmptyView()
    }
}

/// A round search button that expands into a field when clicked (⌘F). Esc clears and collapses it.
struct ExpandingSearch: View {
    @Binding var text: String
    var prompt = "Search"
    @State private var expanded = false
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            if expanded {
                TextField(prompt, text: $text)
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .font(.callout)
                    .frame(width: 190)
                    .onExitCommand { text = ""; collapse() }
                if !text.isEmpty {
                    Button { text = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, expanded ? 8 : 0)
        .frame(width: expanded ? nil : 24, height: 24)
        .background(Capsule().fill(Color.secondary.opacity(expanded ? 0.12 : 0.09)))
        .overlay(Capsule().strokeBorder(focused ? Color.accentColor.opacity(0.6) : .clear, lineWidth: 1.5))
        .contentShape(Capsule())
        .onTapGesture { expand() }
        .onChange(of: focused) { if !focused && text.isEmpty { collapse() } }
        .background {
            Button("Search", action: expand).keyboardShortcut("f", modifiers: .command).opacity(0).allowsHitTesting(false)
        }
        .help("Search (⌘F)")
        .onAppear { if !text.isEmpty { expanded = true } }
    }

    private func expand() {
        withAnimation(.snappy(duration: 0.2)) { expanded = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { focused = true }
    }
    private func collapse() { withAnimation(.snappy(duration: 0.2)) { expanded = false } }
}

/// Icon button that lights up in its color on hover (red ✕, yellow ★, …).
struct HoverIconButton: View {
    let systemName: String
    var activeName: String?
    let color: Color
    var active = false
    let help: String
    var size: CGFloat = 22
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: (active || hovering) ? (activeName ?? systemName) : systemName)
                .font(.system(size: size * 0.5, weight: .medium))
                .foregroundStyle(hovering || active ? color : .secondary)
                .frame(width: size, height: size)
                .background(Circle().fill(hovering ? color.opacity(0.16) : .clear))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .help(help)
    }
}

/// Toggle chip used for filters.
struct Chip: View {
    let label: String
    var icon: String?
    var count: Int?
    let selected: Bool
    var color: Color = .accentColor
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                if let icon { Image(systemName: icon).imageScale(.small) }
                Text(label)
                if let count { Text("\(count)").monospacedDigit().foregroundStyle(selected ? color.opacity(0.8) : .secondary) }
            }
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8).frame(height: 20)
            .background(Capsule().fill(selected ? color.opacity(0.2) : Color.secondary.opacity(hovering ? 0.14 : 0.07)))
            .foregroundStyle(selected ? color : .primary)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

extension FitLabel {
    var color: Color {
        switch self {
        case .excellent: return .green
        case .good: return .teal
        case .okay: return .yellow
        case .poor: return .orange
        case .terrible: return .red
        }
    }
}

struct FitPill: View {
    let fit: Fit?
    var large = false
    var body: some View {
        if let f = fit {
            Text(f.label.label)
                .font((large ? Font.caption : .caption2).weight(.semibold))
                .padding(.horizontal, large ? 8 : 6).padding(.vertical, large ? 2 : 1)
                .background(Capsule().fill(f.label.color.opacity(0.2)))
                .foregroundStyle(f.label.color)
                .help(f.reasons.joined(separator: "\n"))
        } else {
            Text("—").foregroundStyle(.tertiary)
        }
    }
}

func splitList(_ s: String) -> [String] {
    s.split(whereSeparator: { $0 == "," || $0 == "\n" }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
}


/// Pop-up filter that looks like a chip (used in filter bars).
struct FilterMenu<Content: View>: View {
    let label: String
    var icon: String?
    var active = false
    @ViewBuilder var content: Content

    var body: some View {
        Menu { content } label: {
            HStack(spacing: 3) {
                if let icon { Image(systemName: icon).imageScale(.small) }
                Text(label)
                Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold)).opacity(0.6)
            }
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8).frame(height: 20)
            .background(Capsule().fill(active ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.07)))
            .foregroundStyle(active ? Color.accentColor : .primary)
            .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }
}

/// Rounded section used inside detail panels.
struct Card<Content: View>: View {
    var title: String?
    var trailing: AnyView?
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let title {
                HStack {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    trailing
                }
            }
            content
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
    }
}

extension View {
    /// Every page's right-hand details panel starts at the same width.
    func detailsColumnWidth() -> some View {
        inspectorColumnWidth(min: 320, ideal: 380, max: 520)
    }
}
