import SwiftUI

struct WikiView: View {
    @State private var viewModel: WikiViewModel

    init(viewModel: WikiViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        List {
            if let message = viewModel.errorMessage {
                Section { Text(message).foregroundStyle(.red) }
            }
            if viewModel.people.isEmpty && viewModel.projects.isEmpty && viewModel.errorMessage == nil {
                ContentUnavailableView(
                    "아직 쪽지가 없어요",
                    systemImage: "person.text.rectangle",
                    description: Text("하루 정리를 만들면 대화에 나온 사람과 프로젝트가 여기에 쌓여요.")
                )
            }
            noteSection("사람", notes: viewModel.people)
            noteSection("프로젝트", notes: viewModel.projects)
        }
        .navigationTitle("위키")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { viewModel.load() }
        .navigationDestination(for: WikiNote.self) { note in
            WikiNoteView(note: note, viewModel: viewModel)
        }
    }

    @ViewBuilder
    private func noteSection(_ title: String, notes: [WikiNote]) -> some View {
        if !notes.isEmpty {
            Section(title) {
                ForEach(notes, id: \.self) { note in
                    NavigationLink(value: note) {
                        HStack {
                            Text(note.name)
                            Spacer()
                            Text("\(note.facts.count)개")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions {
                        Button("지우기", role: .destructive) { viewModel.delete(note) }
                    }
                }
            }
        }
    }
}

struct WikiNoteView: View {
    let note: WikiNote
    let viewModel: WikiViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirmsDelete = false

    private var days: [(date: Date, facts: [WikiFact])] {
        Dictionary(grouping: note.facts, by: \.date)
            .map { (date: $0.key, facts: $0.value) }
            .sorted { $0.date > $1.date }
    }

    var body: some View {
        List {
            if !note.aliases.isEmpty {
                Section("다른 이름") { Text(note.aliases.joined(separator: ", ")) }
            }
            ForEach(days, id: \.date) { day in
                Section {
                    ForEach(day.facts, id: \.self) { fact in
                        if let hit = viewModel.sourceHit(for: fact) {
                            NavigationLink(value: hit) { Text(fact.text) }
                        } else {
                            Text(fact.text)
                        }
                    }
                } header: {
                    Text(day.date, format: .dateTime.year().month().day())
                }
            }
        }
        .navigationTitle(note.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("지우기", role: .destructive) { confirmsDelete = true }
        }
        .confirmationDialog("이 쪽지를 지울까요?", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("지우기", role: .destructive) {
                viewModel.delete(note)
                dismiss()
            }
        } message: {
            Text("같은 이름은 다음 정리부터 다시 만들지 않아요.")
        }
    }
}
