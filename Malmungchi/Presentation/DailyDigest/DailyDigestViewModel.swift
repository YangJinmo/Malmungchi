import Foundation
import Observation

@MainActor
@Observable
final class DailyDigestViewModel {
    let date: Date
    private(set) var digest: DailyDigest?
    private(set) var isGenerating = false
    var errorMessage: String?
    /// 미리알림에 넣으려고 사용자가 체크한 할 일
    private(set) var selectedTodoIDs: Set<UUID> = []
    private(set) var isAddingReminders = false
    /// 마지막으로 미리알림에 넣은 개수 안내
    var noticeMessage: String?
    /// 미리알림 권한이 꺼져 있어 설정 앱으로 안내해야 할 때 true
    private(set) var needsReminderSettings = false
    /// 캘린더에 넣으려고 편집 화면을 연 일정
    var pendingCalendarEvent: PendingCalendarEvent?

    private let fetchDigest: FetchDailyDigestUseCase
    private let generateDigest: GenerateDailyDigestUseCase
    private let addTodos: AddTodosToRemindersUseCase
    private let exportKnowledge: ExportKnowledgeUseCase?
    private let markEventAdded: MarkEventAddedToCalendarUseCase?
    private let copier: TextCopying?
    private let shareText: DigestShareText

    init(
        date: Date,
        fetchDigest: FetchDailyDigestUseCase,
        generateDigest: GenerateDailyDigestUseCase,
        addTodos: AddTodosToRemindersUseCase,
        exportKnowledge: ExportKnowledgeUseCase? = nil,
        markEventAdded: MarkEventAddedToCalendarUseCase? = nil,
        copier: TextCopying? = nil,
        shareText: DigestShareText = DigestShareText()
    ) {
        self.date = date
        self.fetchDigest = fetchDigest
        self.generateDigest = generateDigest
        self.addTodos = addTodos
        self.exportKnowledge = exportKnowledge
        self.markEventAdded = markEventAdded
        self.copier = copier
        self.shareText = shareText
    }

    // MARK: - 일정

    /// 화면에 보이는 일정 한 줄. 예: "12월 31일 (수) 오후 2:30 정형외과 재진료"
    func text(for event: DigestEvent) -> String {
        shareText.text(for: event)
    }

    func isInCalendar(_ event: DigestEvent) -> Bool {
        digest?.calendarEventIDs.contains(event.id) ?? false
    }

    /// 날짜를 알아야 캘린더에 넣을 수 있다. 날짜를 모르면 복사만 할 수 있다.
    func canAddToCalendar(_ event: DigestEvent) -> Bool {
        event.start != nil
    }

    /// 미리 채운 시스템 일정 편집 화면을 연다. 저장은 사용자가 그 화면에서 직접 한다.
    func startAddingToCalendar(_ event: DigestEvent) {
        guard let digest, let draft = shareText.calendarEvent(for: event, in: digest) else { return }
        pendingCalendarEvent = PendingCalendarEvent(eventID: event.id, draft: draft)
    }

    /// 편집 화면이 닫혔을 때. 저장했으면 넣은 일정으로 기록한다.
    func finishAddingToCalendar(saved: Bool) {
        guard let pending = pendingCalendarEvent else { return }
        pendingCalendarEvent = nil
        guard saved else { return }
        noticeMessage = "캘린더에 넣었어요."
        guard let digest, let markEventAdded else { return }
        do {
            self.digest = try markEventAdded.execute(eventID: pending.eventID, in: digest)
            exportKnowledge?.executeIfConfigured()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - 복사

    var canCopyAll: Bool {
        digest.flatMap { shareText.allText(for: $0) } != nil
    }

    func copy(_ todo: DigestTodo) {
        copyText(shareText.text(for: todo))
    }

    func copy(_ event: DigestEvent) {
        copyText(shareText.text(for: event))
    }

    /// 할 일과 일정을 한 번에 복사한다.
    func copyAll() {
        guard let text = digest.flatMap({ shareText.allText(for: $0) }) else { return }
        copyText(text)
    }

    private func copyText(_ text: String) {
        guard let copier else { return }
        copier.copy(text)
        noticeMessage = "복사했어요. 다른 앱에 붙여넣어 쓰면 돼요."
    }

    func isReminded(_ todo: DigestTodo) -> Bool {
        digest?.remindedTodoIDs.contains(todo.id) ?? false
    }

    func isSelected(_ todo: DigestTodo) -> Bool {
        selectedTodoIDs.contains(todo.id)
    }

    func toggleSelection(_ todo: DigestTodo) {
        guard !isReminded(todo) else { return }
        if selectedTodoIDs.contains(todo.id) {
            selectedTodoIDs.remove(todo.id)
        } else {
            selectedTodoIDs.insert(todo.id)
        }
    }

    var canAddSelected: Bool { !selectedTodoIDs.isEmpty && !isAddingReminders }

    /// 체크한 할 일만 미리알림에 넣는다.
    func addSelectedToReminders() async {
        guard let digest, canAddSelected else { return }
        isAddingReminders = true
        needsReminderSettings = false
        defer { isAddingReminders = false }

        let before = digest.remindedTodoIDs
        do {
            let updated = try await addTodos.execute(todoIDs: selectedTodoIDs, in: digest)
            self.digest = updated
            let added = updated.remindedTodoIDs.subtracting(before).count
            selectedTodoIDs.subtract(updated.remindedTodoIDs)
            noticeMessage = "미리알림에 \(added)개를 넣었어요."
            exportKnowledge?.executeIfConfigured()
        } catch {
            if let latest = try? fetchDigest.execute(on: date) {
                self.digest = latest
                selectedTodoIDs.subtract(latest.remindedTodoIDs)
            }
            needsReminderSettings = (error as? ReminderError) == .accessDenied
            errorMessage = error.localizedDescription
        }
    }

    func load() {
        do {
            digest = try fetchDigest.execute(on: date)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 정리를 만든다. 실패하면 이전 정리는 그대로 두고 이유만 보여준다.
    func generate() async {
        guard !isGenerating else { return }
        isGenerating = true
        defer { isGenerating = false }
        do {
            digest = try await generateDigest.execute(on: date)
            selectedTodoIDs = []
            // 복사가 실패해도 정리는 이미 저장됐다. 이유는 설정 화면에서 알려 준다.
            exportKnowledge?.executeIfConfigured()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// 캘린더 편집 화면에 넘길 일정. 화면이 닫히면 어느 일정이었는지 알아야 해서 id를 같이 둔다.
struct PendingCalendarEvent: Identifiable, Equatable {
    let eventID: UUID
    let draft: NewCalendarEvent

    var id: UUID { eventID }
}
