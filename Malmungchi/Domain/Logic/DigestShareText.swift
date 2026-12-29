import Foundation

/// 하루 정리의 할 일·일정을 다른 앱에 붙여넣기 좋은 글과 캘린더 일정으로 바꾼다.
struct DigestShareText {
    var timeZone: TimeZone = .current
    var locale = Locale(identifier: "ko_KR")
    /// 시각만 알고 끝나는 시각을 모를 때의 길이
    var defaultDuration: TimeInterval = 60 * 60

    /// 예: "견적서 보내기 (금요일)"
    func text(for todo: DigestTodo) -> String {
        guard let due = todo.due else { return todo.text }
        return "\(todo.text) (\(due))"
    }

    /// 예: "12월 31일 (수) 오후 2:30 정형외과 재진료"
    /// 날짜를 모르면 말한 그대로의 때를 붙인다. 예: "정형외과 재진료 (다음 주쯤)"
    func text(for event: DigestEvent) -> String {
        if let start = event.start {
            return "\(dateText(start, includeTime: !event.isAllDay)) \(event.title)"
        }
        if let when = event.when { return "\(event.title) (\(when))" }
        return event.title
    }

    /// 할 일과 일정을 한 번에 복사할 글. 둘 다 없으면 nil.
    func allText(for digest: DailyDigest) -> String? {
        var sections: [String] = []
        if !digest.events.isEmpty {
            sections.append((["일정"] + digest.events.map { "- \(text(for: $0))" }).joined(separator: "\n"))
        }
        if !digest.todos.isEmpty {
            sections.append((["할 일"] + digest.todos.map { "- \(text(for: $0))" }).joined(separator: "\n"))
        }
        return sections.isEmpty ? nil : sections.joined(separator: "\n\n")
    }

    /// 캘린더에 넣을 일정. 날짜를 모르면 nil.
    func calendarEvent(for event: DigestEvent, in digest: DailyDigest) -> NewCalendarEvent? {
        guard let start = event.start else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let end = event.isAllDay
            ? calendar.date(byAdding: .day, value: 1, to: start) ?? start
            : start.addingTimeInterval(defaultDuration)

        var notes: [String] = []
        if let when = event.when { notes.append("말한 때: \(when)") }
        notes.append("말뭉치 \(MarkdownDigestFormatter(timeZone: timeZone).dayString(digest.date)) 하루 정리")
        return NewCalendarEvent(
            title: event.title,
            start: start,
            end: end,
            isAllDay: event.isAllDay,
            notes: notes.joined(separator: "\n")
        )
    }

    private func dateText(_ date: Date, includeTime: Bool) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateFormat = includeTime ? "M월 d일 (E) a h:mm" : "M월 d일 (E)"
        return formatter.string(from: date)
    }
}
