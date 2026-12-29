import Foundation

/// 하루치 받아쓰기를 모아 LLM으로 정리하고 저장한다. 같은 날 다시 하면 덮어쓴다.
struct GenerateDailyDigestUseCase {
    let recordings: RecordingRepository
    let transcripts: TranscriptRepository
    let digests: DigestRepository
    let generator: DailyDigestGenerating
    /// 정리에서 나온 사람·프로젝트를 쪽지에 합친다. 실패해도 하루 정리는 그대로 저장된다.
    var wiki: UpdateWikiUseCase?
    var calendar: Calendar = .current
    var now: () -> Date = Date.init

    /// - Parameter date: 정리할 날. 시각은 무시하고 `calendar` 기준 그 날로 본다.
    @discardableResult
    func execute(on date: Date) async throws -> DailyDigest {
        let day = calendar.startOfDay(for: date)

        let entries = try recordings.fetchAll()
            .filter { calendar.isDate($0.createdAt, inSameDayAs: day) }
            .sorted { $0.createdAt < $1.createdAt }
            .compactMap { recording -> (Recording, Transcript)? in
                guard let transcript = try transcripts.transcript(for: recording.id), !transcript.segments.isEmpty else {
                    return nil
                }
                return (recording, transcript)
            }
            .enumerated()
            .map { offset, pair in
                DigestInput.Entry(
                    number: offset + 1,
                    recordingID: pair.0.id,
                    startedAt: pair.0.createdAt,
                    segments: pair.1.segments
                )
            }

        guard !entries.isEmpty else { throw DigestGenerationError.nothingToDigest }

        let content = try await generator.generate(from: DigestInput(date: day, entries: entries))
        let digest = DailyDigest(
            date: day,
            diary: content.diary,
            todos: content.todos,
            decisions: content.decisions,
            generatedAt: now(),
            model: generator.modelName,
            entities: content.entities,
            events: content.events
        )
        try digests.save(digest)
        try? wiki?.execute(from: digest)
        // 상황 제안은 덤이다. 저장에 실패해도 하루 정리는 그대로 둔다.
        try? applySituations(content.situations)
        return digest
    }

    /// Claude가 제안한 상황을 녹음에 붙인다. 사용자가 직접 고른 상황은 바꾸지 않는다.
    private func applySituations(_ situations: [UUID: Situation]) throws {
        for (recordingID, situation) in situations {
            guard var recording = try recordings.recording(id: recordingID),
                  !recording.situationSetByUser,
                  recording.situation != situation else { continue }
            recording.situation = situation
            try recordings.save(recording)
        }
    }
}

struct FetchDailyDigestUseCase {
    let digests: DigestRepository
    var calendar: Calendar = .current

    func execute(on date: Date) throws -> DailyDigest? {
        try digests.digest(on: calendar.startOfDay(for: date))
    }
}

/// 사용자가 고른 할 일만 미리알림에 넣는다. 자동으로 넣지 않는다.
struct AddTodosToRemindersUseCase {
    let reminders: ReminderAdding
    let digests: DigestRepository
    var dayFormatter = MarkdownDigestFormatter()

    /// - Returns: 미리알림에 넣은 내용이 반영된 정리. 이미 넣은 할 일은 건너뛴다.
    /// 중간에 실패하면 그때까지 넣은 것은 기록하고 에러를 던진다.
    func execute(todoIDs: Set<UUID>, in digest: DailyDigest) async throws -> DailyDigest {
        let pending = digest.todos.filter { todoIDs.contains($0.id) && !digest.remindedTodoIDs.contains($0.id) }
        guard !pending.isEmpty else { return digest }

        switch reminders.access {
        case .granted: break
        case .denied: throw ReminderError.accessDenied
        case .notDetermined:
            guard try await reminders.requestAccess() else { throw ReminderError.accessDenied }
        }

        var updated = digest
        var failure: Error?
        for todo in pending {
            do {
                try reminders.add(NewReminder(title: todo.text, notes: notes(for: todo, in: digest)))
                updated.remindedTodoIDs.insert(todo.id)
            } catch {
                failure = error
                break
            }
        }

        if updated != digest { try digests.save(updated) }
        if let failure { throw failure }
        return updated
    }

    private func notes(for todo: DigestTodo, in digest: DailyDigest) -> String {
        var lines: [String] = []
        if let due = todo.due { lines.append("기한: \(due)") }
        lines.append("말뭉치 \(dayFormatter.dayString(digest.date)) 하루 정리")
        return lines.joined(separator: "\n")
    }
}

/// 캘린더에 넣은 일정을 기록한다. 일정 넣기는 시스템 화면에서 사용자가 직접 마친다.
struct MarkEventAddedToCalendarUseCase {
    let digests: DigestRepository

    func execute(eventID: UUID, in digest: DailyDigest) throws -> DailyDigest {
        guard digest.events.contains(where: { $0.id == eventID }),
              !digest.calendarEventIDs.contains(eventID) else { return digest }
        var updated = digest
        updated.calendarEventIDs.insert(eventID)
        try digests.save(updated)
        return updated
    }
}
