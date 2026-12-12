import SwiftUI
import GigSurCore

/// Saved application questions & answers: paste once, search and reuse forever.
struct AnswersView: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""
    @State private var selection: QA.ID?

    private var rows: [QA] {
        let terms = search.lowercased().split(separator: " ")
        guard !terms.isEmpty else { return model.qas }
        return model.qas.filter { q in
            let hay = "\(q.question) \(q.answer) \(q.tags)".lowercased()
            return terms.allSatisfy { hay.contains($0) }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Answers", subtitle: "\(rows.count)") {
                ExpandingSearch(text: $search, prompt: "Search questions & answers…")
                HoverIconButton(systemName: "plus", color: .accentColor, help: "New answer (⌘N)") { addNew() }
                    .background {
                        Button("") { addNew() }.keyboardShortcut("n", modifiers: .command).opacity(0).allowsHitTesting(false)
                    }
            }
            table
        }
        .toolbar(removing: .title)
        .inspector(isPresented: .constant(true)) {
            Group {
                if let id = selection, let q = model.qas.first(where: { $0.id == id }) {
                    QAEditor(qa: q).id(q.id)
                } else {
                    ContentUnavailableView("Select a question", systemImage: "text.bubble")
                }
            }
            .detailsColumnWidth()
            .environment(model)
        }
        .onAppear { if selection == nil { selection = rows.first?.id } }
    }

    private func addNew() { search = ""; selection = model.newQA() }

    private var table: some View {
        Table(rows, selection: $selection) {
            TableColumn("Question") { q in
                Text(q.question.isEmpty ? "New question" : q.question)
                    .font(.body.weight(.medium)).lineLimit(1)
                    .foregroundStyle(q.question.isEmpty ? .secondary : .primary)
            }
            .width(min: 180, ideal: 300)
            TableColumn("Answer") { q in
                Text(q.answer.isEmpty ? "No answer yet" : q.answer.replacingOccurrences(of: "\n", with: " "))
                    .lineLimit(1).foregroundStyle(.secondary)
            }
            .width(min: 160, ideal: 360)
            TableColumn("Tags") { q in
                Text(q.tags).font(.caption).foregroundStyle(.tint).lineLimit(1)
            }
            .width(min: 60, ideal: 110, max: 200)
            TableColumn("Updated") { q in
                Text(ago(q.updatedAt)).font(.callout).monospacedDigit().foregroundStyle(.secondary)
            }
            .width(min: 50, ideal: 60, max: 72)
        }
        .contextMenu(forSelectionType: QA.ID.self) { ids in
            if let id = ids.first, let q = model.qas.first(where: { $0.id == id }) {
                Button("Copy Answer") { model.copy(q.answer) }
                Divider()
                Button("Delete", role: .destructive) { model.deleteQA(q.id); if selection == q.id { selection = nil } }
            }
        }
        .onDeleteCommand { if let id = selection { model.deleteQA(id); selection = nil } }
        .overlay {
            if model.qas.isEmpty {
                ContentUnavailableView("No saved answers", systemImage: "text.bubble",
                                       description: Text("Press + and paste a question with your answer.\nNext time, just search for it."))
            } else if rows.isEmpty {
                ContentUnavailableView.search(text: search)
            }
        }
    }
}

struct QAEditor: View {
    @Environment(AppModel.self) private var model
    @State private var draft: QA
    @FocusState private var focus: Field?
    enum Field { case question, answer }

    init(qa: QA) { _draft = State(initialValue: qa) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Question").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            TextField("e.g. Why do you want to work here?", text: $draft.question, axis: .vertical)
                .font(.title3.weight(.semibold))
                .textFieldStyle(.plain)
                .lineLimit(1...4)
                .focused($focus, equals: .question)

            HStack {
                Text("Answer").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Text("\(draft.answer.count) chars · \(draft.answer.split { $0.isWhitespace }.count) words")
                    .font(.caption).foregroundStyle(.tertiary).monospacedDigit()
            }
            TextEditor(text: $draft.answer)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
                .focused($focus, equals: .answer)

            HStack {
                Image(systemName: "tag").foregroundStyle(.secondary)
                TextField("Tags", text: $draft.tags, prompt: Text("motivation, salary, …"))
                    .textFieldStyle(.plain).font(.callout)
                Spacer()
                Button {
                    model.copy(draft.answer)
                } label: { Label("Copy", systemImage: "doc.on.doc") }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .keyboardShortcut("c", modifiers: [.command, .shift])
            }
        }
        .padding(14)
        .onAppear { if draft.question.isEmpty { focus = .question } }
        .onChange(of: draft) { model.updateQA(draft) }
    }
}
