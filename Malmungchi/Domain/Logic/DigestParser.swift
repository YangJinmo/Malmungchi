import Foundation

enum DigestParseError: Error, Equatable, LocalizedError {
    case invalidJSON(String)
    case emptyDiary

    var errorDescription: String? {
        switch self {
        case .invalidJSON(let detail): return "정리 결과를 읽지 못했어요. (\(detail))"
        case .emptyDiary: return "정리 결과에 일기 내용이 없어요."
        }
    }
}

/// LLM이 돌려준 JSON을 `DigestContent`로 바꾼다.
///
/// 기대하는 모양:
/// `{"diary": "...", "todos": [{"text", "due"?, "recording"?, "at"?}], "decisions": [{"text", "recording"?, "at"?}],
///  "entities"?: [{"kind": "person"|"project", "name", "facts": [{"text", "recording", "at"?}]}],
///  "events"?: [{"title", "when"?, "date"? "yyyy-MM-dd", "time"? "HH:mm", "recording"?, "at"?}],
///  "situations"?: [{"recording", "situation"}]}`
/// `recording`은 입력의 녹음 번호, `at`은 녹음 시작 기준 초다.
///
/// `entities`, `events`, `situations`는 덤이라서 모양이 틀려도 일기·할 일·결정 사항은 읽는다.
/// 출처(녹음 번호)가 없는 사실은 버리고, 사실이 남지 않은 항목도 버린다.
/// 일정의 날짜·시각이 형식에 맞지 않으면 시각만 버리고 일정은 남긴다(복사는 할 수 있게).
struct DigestParser {
    /// 일정의 날짜·시각을 해석하는 기준 시간대
    var timeZone: TimeZone = .current

    private struct Payload: Decodable {
        struct Item: Decodable {
            let text: String
            let due: String?
            let recording: Int?
            let at: Double?
        }

        struct Fact: Decodable {
            let text: String
            let recording: Int?
            let at: Double?
        }

        struct Entity: Decodable {
            let kind: String
            let name: String
            let facts: [Lossy<Fact>]?
        }

        struct Event: Decodable {
            let title: String
            let when: String?
            let date: String?
            let time: String?
            let recording: Int?
            let at: Double?
        }

        struct SituationGuess: Decodable {
            let recording: Int
            let situation: String
        }

        /// 한 항목이 깨져도 나머지를 읽는다.
        struct Lossy<Value: Decodable>: Decodable {
            let value: Value?
            init(from decoder: Decoder) throws {
                value = try? decoder.singleValueContainer().decode(Value.self)
            }
        }

        let diary: String
        let todos: [Item]?
        let decisions: [Item]?
        let entities: [Lossy<Entity>]
        let events: [Lossy<Event>]
        let situations: [Lossy<SituationGuess>]

        private enum CodingKeys: String, CodingKey { case diary, todos, decisions, entities, events, situations }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            diary = try container.decode(String.self, forKey: .diary)
            todos = try container.decodeIfPresent([Item].self, forKey: .todos)
            decisions = try container.decodeIfPresent([Item].self, forKey: .decisions)
            entities = (try? container.decodeIfPresent([Lossy<Entity>].self, forKey: .entities)) ?? []
            events = (try? container.decodeIfPresent([Lossy<Event>].self, forKey: .events)) ?? []
            situations = (try? container.decodeIfPresent([Lossy<SituationGuess>].self, forKey: .situations)) ?? []
        }
    }

    func parse(_ data: Data, entries: [DigestInput.Entry]) throws -> DigestContent {
        let payload: Payload
        do {
            payload = try JSONDecoder().decode(Payload.self, from: data)
        } catch {
            throw DigestParseError.invalidJSON(Self.describe(error))
        }

        let diary = payload.diary.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !diary.isEmpty else { throw DigestParseError.emptyDiary }

        let idsByNumber = Dictionary(entries.map { ($0.number, $0.recordingID) }, uniquingKeysWith: { first, _ in first })

        func source(for item: Payload.Item) -> DigestSource? {
            guard let number = item.recording, let id = idsByNumber[number] else { return nil }
            return DigestSource(recordingID: id, time: item.at.flatMap { $0 >= 0 ? $0 : nil })
        }

        func clean(_ text: String?) -> String? {
            guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
            return trimmed
        }

        let todos = (payload.todos ?? []).compactMap { item -> DigestTodo? in
            guard let text = clean(item.text) else { return nil }
            return DigestTodo(text: text, due: clean(item.due), source: source(for: item))
        }
        let decisions = (payload.decisions ?? []).compactMap { item -> DigestDecision? in
            guard let text = clean(item.text) else { return nil }
            return DigestDecision(text: text, source: source(for: item))
        }

        let entities = payload.entities.compactMap { $0.value }.compactMap { raw -> DigestEntity? in
            guard let kind = DigestEntityKind(rawValue: raw.kind), let name = clean(raw.name) else { return nil }
            let facts = (raw.facts ?? []).compactMap { $0.value }.compactMap { fact -> DigestFact? in
                guard let text = clean(fact.text),
                      let number = fact.recording, let id = idsByNumber[number] else { return nil }
                return DigestFact(text: text, source: DigestSource(recordingID: id, time: fact.at.flatMap { $0 >= 0 ? $0 : nil }))
            }
            return facts.isEmpty ? nil : DigestEntity(kind: kind, name: name, facts: facts)
        }

        let events = payload.events.compactMap { $0.value }.compactMap { raw -> DigestEvent? in
            guard let title = clean(raw.title) else { return nil }
            let start = startDate(date: clean(raw.date), time: clean(raw.time))
            var eventSource: DigestSource?
            if let number = raw.recording, let id = idsByNumber[number] {
                eventSource = DigestSource(recordingID: id, time: raw.at.flatMap { $0 >= 0 ? $0 : nil })
            }
            return DigestEvent(
                title: title,
                when: clean(raw.when),
                start: start?.date,
                isAllDay: start?.isAllDay ?? false,
                source: eventSource
            )
        }

        var situations: [UUID: Situation] = [:]
        for guess in payload.situations.compactMap({ $0.value }) {
            guard let id = idsByNumber[guess.recording], let situation = Situation(rawValue: guess.situation) else { continue }
            situations[id] = situation
        }

        return DigestContent(
            diary: diary,
            todos: todos,
            decisions: decisions,
            entities: entities,
            events: events,
            situations: situations
        )
    }

    /// "2026-12-31"과 "14:30"을 시각으로 바꾼다. 날짜가 없거나 형식이 틀리면 nil.
    /// 시각이 없거나 틀리면 그 날 하루 종일 일정으로 본다.
    private func startDate(date: String?, time: String?) -> (date: Date, isAllDay: Bool)? {
        guard let date else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.isLenient = false

        formatter.dateFormat = "yyyy-MM-dd"
        guard let day = formatter.date(from: date) else { return nil }

        if let time {
            formatter.dateFormat = "yyyy-MM-dd HH:mm"
            if let moment = formatter.date(from: "\(date) \(time)") {
                return (moment, false)
            }
        }
        return (day, true)
    }

    private static func describe(_ error: Error) -> String {
        guard let decoding = error as? DecodingError else { return "JSON이 아니에요" }
        switch decoding {
        case .keyNotFound(let key, _): return "\(key.stringValue) 항목이 없어요"
        case .typeMismatch(_, let context), .valueNotFound(_, let context):
            return "\(context.codingPath.map(\.stringValue).joined(separator: ".")) 형식이 달라요"
        case .dataCorrupted: return "JSON이 아니에요"
        @unknown default: return "알 수 없는 형식이에요"
        }
    }
}
