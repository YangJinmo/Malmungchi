import Foundation
import Testing
@testable import Malmungchi

private let recordingID = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
private let day1 = Fixtures.date(2026, 11, 4)
private let day2 = Fixtures.date(2026, 11, 11)
private let editTime = Fixtures.date(2026, 12, 20)

private func fact(_ text: String, on date: Date = day1, at time: TimeInterval = 5) -> WikiFact {
    WikiFact(date: date, text: text, source: DigestSource(recordingID: recordingID, time: time))
}

private func note(
    _ kind: DigestEntityKind,
    _ name: String,
    aliases: [String] = [],
    facts: [WikiFact] = [],
    updated: Date = day1
) -> WikiNote {
    WikiNote(kind: kind, name: name, aliases: aliases, facts: facts.isEmpty ? [fact("\(name) 이야기")] : facts, updatedAt: updated)
}

private func makeWiki(_ notes: [WikiNote]) throws -> InMemoryWikiRepository {
    let wiki = InMemoryWikiRepository()
    for note in notes { try wiki.save(note) }
    return wiki
}

@Suite("RenameWikiNoteUseCase")
struct RenameWikiNoteUseCaseTests {
    private func makeSUT(_ notes: [WikiNote]) throws -> (useCase: RenameWikiNoteUseCase, wiki: InMemoryWikiRepository) {
        let wiki = try makeWiki(notes)
        return (RenameWikiNoteUseCase(wiki: wiki, now: { editTime }), wiki)
    }

    @Test("이름을 바꾸면 사실은 그대로 두고, 옛 이름은 다른 이름으로 남긴다")
    func renamesAndKeepsOldNameAsAlias() throws {
        let original = note(.person, "김대리", aliases: ["대리님"])
        let sut = try makeSUT([original])

        try sut.useCase.execute(original, to: "김팀장")

        let renamed = try #require(sut.wiki.stored.first)
        #expect(sut.wiki.stored.count == 1)
        #expect(renamed.name == "김팀장")
        #expect(renamed.aliases == ["대리님", "김대리"])
        #expect(renamed.facts == original.facts)
        #expect(renamed.updatedAt == editTime)
    }

    @Test("새 이름은 공백과 끝의 '님'을 다듬어 저장한다")
    func cleansTheNewName() throws {
        let original = note(.person, "김대리")
        let sut = try makeSUT([original])

        try sut.useCase.execute(original, to: "  김   팀장님 ")

        #expect(sut.wiki.stored.map(\.name) == ["김 팀장"])
    }

    @Test("이름이 비어 있으면 바꾸지 않고 오류를 낸다")
    func rejectsAnEmptyName() throws {
        let original = note(.person, "김대리")
        let sut = try makeSUT([original])

        #expect(throws: WikiEditError.emptyName) { try sut.useCase.execute(original, to: "   ") }
        #expect(sut.wiki.stored == [original])
    }

    @Test("같은 종류에 그 이름이나 별칭을 가진 쪽지가 있으면 바꾸지 않는다")
    func rejectsANameThatIsTaken() throws {
        let original = note(.person, "김대리")
        let other = note(.person, "박과장", aliases: ["박 팀장"])
        let sut = try makeSUT([original, other])

        #expect(throws: WikiEditError.nameTaken("박과장")) { try sut.useCase.execute(original, to: "박 과장님") }
        #expect(throws: WikiEditError.nameTaken("박과장")) { try sut.useCase.execute(original, to: "박팀장") }
        #expect(Set(sut.wiki.stored) == [original, other])
    }

    @Test("다른 종류의 쪽지와 이름이 같아도 된다")
    func allowsTheSameNameInAnotherKind() throws {
        let original = note(.person, "김대리")
        let project = note(.project, "리뉴얼")
        let sut = try makeSUT([original, project])

        try sut.useCase.execute(original, to: "리뉴얼")

        #expect(Set(sut.wiki.stored.map(\.name)) == ["리뉴얼"])
        #expect(sut.wiki.stored.count == 2)
    }

    @Test("대소문자만 바꿔도 쪽지가 하나로 남고 자기 이름을 별칭으로 달지 않는다")
    func changingOnlyTheCaseKeepsOneNote() throws {
        let original = note(.person, "kim")
        let sut = try makeSUT([original])

        try sut.useCase.execute(original, to: "Kim")

        #expect(sut.wiki.stored.count == 1)
        #expect(sut.wiki.stored.first?.name == "Kim")
        #expect(sut.wiki.stored.first?.aliases == [])
    }

    @Test("자기 별칭으로 바꾸면 그 별칭은 빠지고 옛 이름이 별칭이 된다")
    func renamingToOwnAliasSwapsThem() throws {
        let original = note(.person, "김대리", aliases: ["김 팀장"])
        let sut = try makeSUT([original])

        try sut.useCase.execute(original, to: "김팀장")

        #expect(sut.wiki.stored.first?.name == "김팀장")
        #expect(sut.wiki.stored.first?.aliases == ["김대리"])
    }

    @Test("바꾼 뒤 다음 정리에서 옛 이름이 나와도 같은 쪽지로 간다")
    func oldNameStillRoutesToTheNote() throws {
        let original = note(.person, "김대리")
        let sut = try makeSUT([original])
        try sut.useCase.execute(original, to: "김팀장")

        let digest = DailyDigest(
            date: day2, diary: "일기", todos: [], decisions: [], generatedAt: day2, model: "m",
            entities: [DigestEntity(kind: .person, name: "김대리", facts: [DigestFact(text: "새 소식", source: DigestSource(recordingID: recordingID, time: 1))])]
        )
        try UpdateWikiUseCase(wiki: sut.wiki, now: { editTime }).execute(from: digest)

        #expect(sut.wiki.stored.count == 1)
        #expect(sut.wiki.stored.first?.name == "김팀장")
        #expect(sut.wiki.stored.first?.facts.count == 2)
    }
}

@Suite("MergeWikiNotesUseCase")
struct MergeWikiNotesUseCaseTests {
    private func makeSUT(_ notes: [WikiNote]) throws -> (useCase: MergeWikiNotesUseCase, wiki: InMemoryWikiRepository) {
        let wiki = try makeWiki(notes)
        return (MergeWikiNotesUseCase(wiki: wiki, now: { editTime }), wiki)
    }

    @Test("사실을 날짜 순으로 합치고, 똑같은 사실은 한 번만 남기고, 합친 쪽지는 지운다")
    func mergesFacts() throws {
        let shared = fact("견적서 금요일", on: day1, at: 10)
        let target = note(.person, "김대리", facts: [shared, fact("늦게 온 소식", on: day2)])
        let source = note(.person, "김 팀장", facts: [fact("더 이른 소식", on: Fixtures.date(2026, 11, 1)), shared])
        let sut = try makeSUT([target, source])

        try sut.useCase.execute(source, into: target)

        #expect(sut.wiki.stored.count == 1)
        let merged = try #require(sut.wiki.stored.first)
        #expect(merged.name == "김대리")
        #expect(merged.facts.map(\.text) == ["더 이른 소식", "견적서 금요일", "늦게 온 소식"])
        #expect(merged.updatedAt == editTime)
    }

    @Test("같은 날 사실은 받는 쪽지 것이 먼저 온다")
    func keepsTargetFirstWithinADay() throws {
        let target = note(.person, "김대리", facts: [fact("받는 쪽")])
        let source = note(.person, "박과장", facts: [fact("합치는 쪽", at: 1)])
        let sut = try makeSUT([target, source])

        try sut.useCase.execute(source, into: target)

        #expect(sut.wiki.stored.first?.facts.map(\.text) == ["받는 쪽", "합치는 쪽"])
    }

    @Test("합친 쪽지의 이름과 별칭이 받는 쪽지의 다른 이름이 되고, 겹치는 이름은 한 번만 남는다")
    func mergesAliases() throws {
        let target = note(.person, "김대리", aliases: ["대리님", "KDR"])
        let source = note(.person, "김팀장", aliases: ["김 대리", "kdr", "팀장님"])
        let sut = try makeSUT([target, source])

        try sut.useCase.execute(source, into: target)

        #expect(sut.wiki.stored.first?.aliases == ["대리님", "KDR", "김팀장", "팀장님"])
    }

    @Test("합친 뒤 다음 정리에서 합친 쪽지의 이름이 나와도 받는 쪽지로 간다")
    func mergedNameRoutesToTarget() throws {
        let target = note(.person, "김대리")
        let source = note(.person, "김팀장")
        let sut = try makeSUT([target, source])
        try sut.useCase.execute(source, into: target)

        let digest = DailyDigest(
            date: day2, diary: "일기", todos: [], decisions: [], generatedAt: day2, model: "m",
            entities: [DigestEntity(kind: .person, name: "김팀장", facts: [DigestFact(text: "새 소식", source: DigestSource(recordingID: recordingID, time: 1))])]
        )
        try UpdateWikiUseCase(wiki: sut.wiki, now: { editTime }).execute(from: digest)

        #expect(sut.wiki.stored.map(\.name) == ["김대리"])
        #expect(sut.wiki.stored.first?.facts.count == 3)
    }

    @Test("사람과 프로젝트는 합치지 않는다")
    func rejectsDifferentKinds() throws {
        let person = note(.person, "김대리")
        let project = note(.project, "리뉴얼")
        let sut = try makeSUT([person, project])

        #expect(throws: WikiEditError.differentKind) { try sut.useCase.execute(project, into: person) }
        #expect(Set(sut.wiki.stored) == [person, project])
    }

    @Test("자기 자신과는 합치지 않는다")
    func rejectsMergingIntoItself() throws {
        let person = note(.person, "김대리")
        let sut = try makeSUT([person])

        #expect(throws: WikiEditError.sameNote) { try sut.useCase.execute(person, into: person) }
        #expect(sut.wiki.stored == [person])
    }
}

@Suite("위키 편집과 마크다운 링크")
struct WikiEditLinkTests {
    @Test("이름을 바꾸면 다른 쪽지에 남아 있던 옛 이름 링크를 새로 고친다")
    func renameRefreshesLinksInOtherNotes() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("wiki-edit-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = try FileWikiRepository(directory: directory, formatter: MarkdownWikiFormatter(timeZone: Fixtures.seoul))
        let person = note(.person, "김대리")
        let project = note(.project, "리뉴얼", facts: [fact("김대리가 시안을 맡았다")])
        try repository.save(person)
        try repository.save(project)
        let projectMarkdown = directory.appendingPathComponent("Projects/리뉴얼.md")
        #expect(try String(contentsOf: projectMarkdown, encoding: .utf8).contains("[[People/김대리|김대리]]"))

        try RenameWikiNoteUseCase(wiki: repository, now: { editTime }).execute(person, to: "김팀장")

        let after = try String(contentsOf: projectMarkdown, encoding: .utf8)
        #expect(!after.contains("People/김대리"))
        #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("People/김팀장.md").path))
        #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent("People/김대리.md").path))
    }
}
