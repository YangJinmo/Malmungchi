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
    @State private var isRenaming = false
    @State private var newName = ""
    @State private var choosesMergeTarget = false
    @State private var failure: String?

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
            Menu {
                Button("이름 바꾸기", systemImage: "pencil") {
                    newName = note.name
                    isRenaming = true
                }
                if !viewModel.mergeTargets(for: note).isEmpty {
                    Button("다른 쪽지와 합치기", systemImage: "arrow.triangle.merge") { choosesMergeTarget = true }
                }
                Button("지우기", systemImage: "trash", role: .destructive) { confirmsDelete = true }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
        .alert("이름 바꾸기", isPresented: $isRenaming) {
            TextField("이름", text: $newName)
            Button("취소", role: .cancel) {}
            Button("바꾸기") {
                if viewModel.rename(note, to: newName) { dismiss() } else { failure = viewModel.errorMessage }
            }
        } message: {
            Text("옛 이름도 다른 이름으로 남아서, 다음 정리에 나와도 이 쪽지로 와요.")
        }
        .confirmationDialog("어느 쪽지에 합칠까요?", isPresented: $choosesMergeTarget, titleVisibility: .visible) {
            ForEach(viewModel.mergeTargets(for: note), id: \.self) { target in
                Button(target.name) {
                    if viewModel.merge(note, into: target) { dismiss() } else { failure = viewModel.errorMessage }
                }
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text("고른 쪽지로 사실이 모이고, 이 쪽지는 사라져요.")
        }
        .alert(
            "고치지 못했어요",
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
        ) {
            Button("확인") {}
        } message: {
            Text(failure ?? "")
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
