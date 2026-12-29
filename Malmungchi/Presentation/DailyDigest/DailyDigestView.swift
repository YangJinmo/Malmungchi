import SwiftUI

struct DailyDigestRoute: Hashable {
    let date: Date
}

struct DailyDigestView: View {
    @State private var viewModel: DailyDigestViewModel

    init(viewModel: DailyDigestViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        List {
            if let digest = viewModel.digest {
                Section("일기") {
                    Text(digest.diary)
                        .textSelection(.enabled)
                }

                Section("할 일") {
                    if digest.todos.isEmpty {
                        Text("없어요").foregroundStyle(.secondary)
                    }
                    ForEach(digest.todos) { todo in
                        Button {
                            viewModel.toggleSelection(todo)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: icon(for: todo))
                                    .foregroundStyle(viewModel.isReminded(todo) ? Color.green : Color.accentColor)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(todo.text)
                                    if let due = todo.due {
                                        Text(due).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                .foregroundStyle(.primary)
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.isReminded(todo))
                        .contextMenu {
                            Button {
                                viewModel.copy(todo)
                            } label: {
                                Label("복사", systemImage: "doc.on.doc")
                            }
                        }
                        .accessibilityHint(viewModel.isReminded(todo) ? "이미 미리알림에 넣었어요" : "눌러서 미리알림에 넣을 항목으로 고르기")
                    }
                    if !digest.todos.isEmpty {
                        Button {
                            Task { await viewModel.addSelectedToReminders() }
                        } label: {
                            HStack {
                                if viewModel.isAddingReminders { ProgressView() }
                                Text("고른 할 일을 미리알림에 넣기")
                            }
                        }
                        .disabled(!viewModel.canAddSelected)
                    }
                }

                if !digest.events.isEmpty {
                    Section {
                        ForEach(digest.events) { event in
                            EventRow(
                                text: viewModel.text(for: event),
                                isInCalendar: viewModel.isInCalendar(event),
                                canAddToCalendar: viewModel.canAddToCalendar(event),
                                onAdd: { viewModel.startAddingToCalendar(event) },
                                onCopy: { viewModel.copy(event) }
                            )
                        }
                    } header: {
                        Text("일정")
                    } footer: {
                        Text("캘린더에 넣으면 일정 화면에서 확인하고 저장해요. 날짜를 모르는 일정은 복사해서 쓰세요.")
                    }
                }

                Section("결정 사항") {
                    if digest.decisions.isEmpty {
                        Text("없어요").foregroundStyle(.secondary)
                    }
                    ForEach(Array(digest.decisions.enumerated()), id: \.offset) { _, decision in
                        Text(decision.text)
                    }
                }

                if viewModel.canCopyAll {
                    Section {
                        Button {
                            viewModel.copyAll()
                        } label: {
                            Label("일정·할 일 모두 복사", systemImage: "doc.on.doc")
                        }
                    }
                }

                Section {
                    Text("\(digest.generatedAt, format: .dateTime.month().day().hour().minute()) · \(digest.model)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .overlay {
            if viewModel.digest == nil && !viewModel.isGenerating {
                ContentUnavailableView(
                    "아직 정리하지 않았어요",
                    systemImage: "text.book.closed",
                    description: Text("아래 버튼으로 이 날의 받아쓰기를 일기·할 일·결정 사항으로 정리해요.")
                )
            }
        }
        .navigationTitle(Text(viewModel.date, format: .dateTime.month().day().weekday(.wide)))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button {
                Task { await viewModel.generate() }
            } label: {
                HStack(spacing: 8) {
                    if viewModel.isGenerating { ProgressView().tint(.white) }
                    Text(viewModel.isGenerating ? "정리하는 중…" : (viewModel.digest == nil ? "하루 정리하기" : "다시 정리하기"))
                }
                .font(.headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 28)
                .padding(.vertical, 14)
                .background(Color.accentColor, in: Capsule())
            }
            .disabled(viewModel.isGenerating)
            .padding(.bottom, 8)
        }
        .alert(
            "문제가 생겼어요",
            isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.errorMessage = nil } }
            )
        ) {
            if viewModel.needsReminderSettings {
                Button("설정 열기") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            }
            Button("확인", role: .cancel) {}
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
        .sheet(item: $viewModel.pendingCalendarEvent) { pending in
            CalendarEventEditor(draft: pending.draft) { saved in
                viewModel.finishAddingToCalendar(saved: saved)
            }
            .ignoresSafeArea()
        }
        .alert(
            "알림",
            isPresented: Binding(
                get: { viewModel.noticeMessage != nil },
                set: { if !$0 { viewModel.noticeMessage = nil } }
            )
        ) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(viewModel.noticeMessage ?? "")
        }
        .onAppear { viewModel.load() }
    }

    private func icon(for todo: DigestTodo) -> String {
        if viewModel.isReminded(todo) { return "checkmark.circle.fill" }
        return viewModel.isSelected(todo) ? "checkmark.circle" : "circle"
    }
}

private struct EventRow: View {
    let text: String
    let isInCalendar: Bool
    let canAddToCalendar: Bool
    let onAdd: () -> Void
    let onCopy: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: isInCalendar ? "calendar.badge.checkmark" : "calendar")
                .foregroundStyle(isInCalendar ? Color.green : Color.accentColor)
            Text(text)
            Spacer(minLength: 0)
            Menu {
                Button(action: onAdd) {
                    Label(isInCalendar ? "캘린더에 한 번 더 넣기" : "캘린더에 넣기", systemImage: "calendar.badge.plus")
                }
                .disabled(!canAddToCalendar)
                Button(action: onCopy) {
                    Label("복사", systemImage: "doc.on.doc")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .accessibilityLabel("일정 메뉴")
        }
    }
}
