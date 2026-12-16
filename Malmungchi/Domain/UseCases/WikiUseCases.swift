import Foundation

/// 하루 정리에서 나온 사람·프로젝트를 위키 쪽지에 합친다. 합치는 일은 모두 기기 안에서 한다.
///
/// - 이름은 `WikiNaming`으로 다듬어 같은 이름이면 같은 쪽지로 보낸다. 종류(사람/프로젝트)가 다르면 다른 쪽지다.
/// - 같은 날의 정리를 다시 만들면 그 날 사실만 통째로 바꾼다. 같은 사실이 두 번 쌓이지 않는다.
/// - 지운 이름 목록에 있는 이름은 건너뛴다.
struct UpdateWikiUseCase {
    let wiki: WikiRepository
    var now: () -> Date = Date.init

    func execute(from digest: DailyDigest) throws {
        guard !digest.entities.isEmpty else { return }

        var notes = try wiki.notes()
        let ignored = try wiki.ignoredKeys()
        var dayCleared: Set<Int> = []
        var changed: Set<Int> = []

        for entity in digest.entities {
            let key = WikiNaming.key(for: entity.name)
            let facts = entity.facts.compactMap { fact -> WikiFact? in
                let text = fact.text.trimmingCharacters(in: .whitespacesAndNewlines)
                return text.isEmpty ? nil : WikiFact(date: digest.date, text: text, source: fact.source)
            }
            guard !key.isEmpty, !ignored.contains(key), !facts.isEmpty else { continue }

            let display = WikiNaming.displayName(for: entity.name)
            let index: Int
            if let found = notes.firstIndex(where: { Self.matches($0, kind: entity.kind, key: key) }) {
                index = found
                if display != notes[index].name, !notes[index].aliases.contains(display) {
                    notes[index].aliases.append(display)
                }
            } else {
                notes.append(WikiNote(kind: entity.kind, name: display, aliases: [], facts: [], updatedAt: now()))
                index = notes.count - 1
            }

            if dayCleared.insert(index).inserted {
                notes[index].facts.removeAll { $0.date == digest.date }
            }
            notes[index].facts.append(contentsOf: facts)
            changed.insert(index)
        }

        for index in changed.sorted() {
            notes[index].facts = Self.sortedByDate(notes[index].facts)
            notes[index].updatedAt = now()
            try wiki.save(notes[index])
        }
    }

    private static func matches(_ note: WikiNote, kind: DigestEntityKind, key: String) -> Bool {
        guard note.kind == kind else { return false }
        return WikiNaming.key(for: note.name) == key || note.aliases.contains { WikiNaming.key(for: $0) == key }
    }

    /// 날짜 순으로 정렬하되 같은 날 안에서는 쌓인 순서를 지킨다.
    private static func sortedByDate(_ facts: [WikiFact]) -> [WikiFact] {
        facts.enumerated()
            .sorted { ($0.element.date, $0.offset) < ($1.element.date, $1.offset) }
            .map(\.element)
    }
}
