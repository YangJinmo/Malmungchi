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
    static func sortedByDate(_ facts: [WikiFact]) -> [WikiFact] {
        facts.enumerated()
            .sorted { ($0.element.date, $0.offset) < ($1.element.date, $1.offset) }
            .map(\.element)
    }
}

/// 쪽지를 고치다 막혔을 때의 이유.
enum WikiEditError: LocalizedError, Equatable {
    case emptyName
    /// 이미 그 이름(또는 별칭)을 쓰는 쪽지가 있다. 값은 그 쪽지의 이름.
    case nameTaken(String)
    case differentKind
    case sameNote

    var errorDescription: String? {
        switch self {
        case .emptyName: return "이름을 입력해 주세요."
        case .nameTaken(let name): return "'\(name)' 쪽지가 이미 있어요. 같은 대상이면 합치기를 써 보세요."
        case .differentKind: return "사람과 프로젝트는 합칠 수 없어요."
        case .sameNote: return "같은 쪽지끼리는 합칠 수 없어요."
        }
    }
}

/// 쪽지 이름을 바꾼다. 옛 이름은 다른 이름으로 남아, 다음 정리에서 그 이름이 나와도 이 쪽지로 간다.
struct RenameWikiNoteUseCase {
    let wiki: WikiRepository
    var now: () -> Date = Date.init

    func execute(_ note: WikiNote, to newName: String) throws {
        let key = WikiNaming.key(for: newName)
        guard !key.isEmpty else { throw WikiEditError.emptyName }
        let display = WikiNaming.displayName(for: newName)

        let others = try wiki.notes().filter { !WikiEdit.isSame($0, note) }
        if let taken = others.first(where: { $0.kind == note.kind && WikiEdit.answers(to: key, $0) }) {
            throw WikiEditError.nameTaken(taken.name)
        }

        var aliases = note.aliases
        if WikiNaming.key(for: note.name) != key { aliases.append(note.name) }
        let renamed = WikiNote(
            kind: note.kind,
            name: display,
            aliases: WikiEdit.uniqueNames(aliases, excludingKey: key),
            facts: note.facts,
            updatedAt: now()
        )

        try wiki.save(renamed)
        if !WikiEdit.isSameFile(renamed, note) { try wiki.delete(note) }
        try WikiEdit.refresh(others, in: wiki)
    }
}

/// 같은 대상인 두 쪽지를 하나로 합친다. 합치는 쪽지(source)는 지우고, 그 이름은 받는 쪽지(target)의 다른 이름이 된다.
struct MergeWikiNotesUseCase {
    let wiki: WikiRepository
    var now: () -> Date = Date.init

    func execute(_ source: WikiNote, into target: WikiNote) throws {
        guard source.kind == target.kind else { throw WikiEditError.differentKind }
        guard !WikiEdit.isSameFile(source, target) else { throw WikiEditError.sameNote }

        var facts: [WikiFact] = []
        for fact in target.facts + source.facts where !facts.contains(fact) { facts.append(fact) }

        let merged = WikiNote(
            kind: target.kind,
            name: target.name,
            aliases: WikiEdit.uniqueNames(
                target.aliases + [source.name] + source.aliases,
                excludingKey: WikiNaming.key(for: target.name)
            ),
            facts: UpdateWikiUseCase.sortedByDate(facts),
            updatedAt: now()
        )

        let others = try wiki.notes().filter { !WikiEdit.isSame($0, source) && !WikiEdit.isSame($0, target) }
        try wiki.save(merged)
        try wiki.delete(source)
        try WikiEdit.refresh(others, in: wiki)
    }
}

private enum WikiEdit {
    /// 같은 쪽지(종류와 이름이 같음)인가.
    static func isSame(_ a: WikiNote, _ b: WikiNote) -> Bool {
        a.kind == b.kind && a.name == b.name
    }

    /// 저장소에서 같은 파일을 가리키는가. 대소문자와 유니코드 표기 차이는 같은 파일이다.
    static func isSameFile(_ a: WikiNote, _ b: WikiNote) -> Bool {
        a.kind == b.kind && fileKey(a.name) == fileKey(b.name)
    }

    /// 그 열쇠로 불리는 쪽지인가(이름 또는 다른 이름).
    static func answers(to key: String, _ note: WikiNote) -> Bool {
        WikiNaming.key(for: note.name) == key || note.aliases.contains { WikiNaming.key(for: $0) == key }
    }

    /// 열쇠가 같은 이름은 먼저 나온 것만 남기고, 빈 이름과 `excludingKey`와 같은 이름은 뺀다.
    static func uniqueNames(_ names: [String], excludingKey excluded: String) -> [String] {
        var seen: Set<String> = [excluded]
        return names.filter { name in
            let key = WikiNaming.key(for: name)
            return !key.isEmpty && seen.insert(key).inserted
        }
    }

    /// 다른 쪽지의 마크다운에 남은 옛 이름 링크를 새로 고치려고 그대로 다시 저장한다.
    static func refresh(_ notes: [WikiNote], in wiki: WikiRepository) throws {
        for note in notes { try wiki.save(note) }
    }

    private static func fileKey(_ name: String) -> String {
        WikiNaming.fileName(for: name).precomposedStringWithCanonicalMapping.lowercased()
    }
}
