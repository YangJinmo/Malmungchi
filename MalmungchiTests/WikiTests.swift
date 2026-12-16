import Foundation
import Testing
@testable import Malmungchi

@Suite("WikiNaming")
struct WikiNamingTests {
    @Test("공백, 대소문자, 호칭 '님'을 떼어 같은 이름으로 본다")
    func normalizesNames() {
        #expect(WikiNaming.key(for: "김 대리") == WikiNaming.key(for: "김대리"))
        #expect(WikiNaming.key(for: "김 대리님") == WikiNaming.key(for: "김 대리"))
        #expect(WikiNaming.key(for: "  Alice ") == WikiNaming.key(for: "alice"))
        #expect(WikiNaming.key(for: "가을 행사") != WikiNaming.key(for: "봄 행사"))
    }

    @Test("호칭만 있는 이름은 그대로 둔다")
    func keepsNameThatIsOnlyAnHonorific() {
        #expect(WikiNaming.key(for: "님") == "님")
        #expect(WikiNaming.key(for: "   ").isEmpty)
    }

    @Test("보여 줄 이름은 공백을 다듬고 호칭을 뗀다")
    func displayName() {
        #expect(WikiNaming.displayName(for: "  김   대리님 ") == "김 대리")
        #expect(WikiNaming.displayName(for: "Alice") == "Alice")
    }
}

@Suite("UpdateWikiUseCase")
struct UpdateWikiUseCaseTests {
    private let recordingID = UUID()
    private let day1 = Fixtures.date(2026, 11, 4)
    private let day2 = Fixtures.date(2026, 11, 11)

    private func fact(_ text: String, at time: TimeInterval = 5) -> DigestFact {
        DigestFact(text: text, source: DigestSource(recordingID: recordingID, time: time))
    }

    private func digest(on date: Date, _ entities: [DigestEntity]) -> DailyDigest {
        DailyDigest(date: date, diary: "일기", todos: [], decisions: [], generatedAt: date, model: "m", entities: entities)
    }

    private func makeSUT() -> (useCase: UpdateWikiUseCase, wiki: InMemoryWikiRepository) {
        let wiki = InMemoryWikiRepository()
        return (UpdateWikiUseCase(wiki: wiki, now: { Fixtures.date(2026, 12, 1) }), wiki)
    }

    @Test("그 날 나온 사람·프로젝트가 쪽지로 쌓이고 사실에 날짜와 출처가 붙는다")
    func createsNotes() throws {
        let sut = makeSUT()

        try sut.useCase.execute(from: digest(on: day1, [
            DigestEntity(kind: .person, name: "김 대리", facts: [fact("견적서를 보내기로 했다", at: 75)]),
            DigestEntity(kind: .project, name: "가을 행사", facts: [fact("장소를 정했다")]),
        ]))

        #expect(sut.wiki.stored.count == 2)
        let person = try #require(sut.wiki.stored.first { $0.kind == .person })
        #expect(person.name == "김 대리")
        #expect(person.facts == [
            WikiFact(date: day1, text: "견적서를 보내기로 했다", source: DigestSource(recordingID: recordingID, time: 75)),
        ])
        #expect(person.updatedAt == Fixtures.date(2026, 12, 1))
    }

    @Test("같은 날을 다시 정리해도 같은 사실이 두 번 쌓이지 않고 그 날 사실만 바뀐다")
    func regeneratingTheSameDayReplacesThatDaysFacts() throws {
        let sut = makeSUT()
        let person = { (text: String) in DigestEntity(kind: .person, name: "김 대리", facts: [self.fact(text)]) }

        try sut.useCase.execute(from: digest(on: day1, [person("처음 정리")]))
        try sut.useCase.execute(from: digest(on: day2, [person("다른 날")]))
        try sut.useCase.execute(from: digest(on: day1, [person("다시 정리")]))
        try sut.useCase.execute(from: digest(on: day1, [person("다시 정리")]))

        #expect(sut.wiki.stored.count == 1)
        #expect(sut.wiki.stored[0].facts.map(\.text) == ["다시 정리", "다른 날"])
    }

    @Test("호칭이나 띄어쓰기가 달라도 같은 쪽지에 쌓이고 다른 표기는 다른 이름으로 기억한다")
    func variantSpellingsGoToTheSameNote() throws {
        let sut = makeSUT()

        try sut.useCase.execute(from: digest(on: day1, [DigestEntity(kind: .person, name: "김 대리", facts: [fact("하나")])]))
        try sut.useCase.execute(from: digest(on: day2, [DigestEntity(kind: .person, name: "김대리님", facts: [fact("둘")])]))

        #expect(sut.wiki.stored.count == 1)
        #expect(sut.wiki.stored[0].name == "김 대리")
        #expect(sut.wiki.stored[0].aliases == ["김대리"])
        #expect(sut.wiki.stored[0].facts.map(\.text) == ["하나", "둘"])
    }

    @Test("다른 이름으로 기억해 둔 이름도 같은 쪽지로 간다")
    func aliasesRouteToTheNote() throws {
        let sut = makeSUT()
        try sut.wiki.save(WikiNote(kind: .person, name: "김 대리", aliases: ["대리"], facts: [], updatedAt: day1))

        try sut.useCase.execute(from: digest(on: day2, [DigestEntity(kind: .person, name: "대리", facts: [fact("말했다")])]))

        #expect(sut.wiki.stored.count == 1)
        #expect(sut.wiki.stored[0].facts.map(\.text) == ["말했다"])
    }

    @Test("같은 이름이어도 사람과 프로젝트는 다른 쪽지다")
    func kindsAreSeparate() throws {
        let sut = makeSUT()

        try sut.useCase.execute(from: digest(on: day1, [
            DigestEntity(kind: .person, name: "가을", facts: [fact("사람")]),
            DigestEntity(kind: .project, name: "가을", facts: [fact("프로젝트")]),
        ]))

        #expect(sut.wiki.stored.count == 2)
    }

    @Test("한 번의 정리 안에서 같은 이름으로 합쳐지는 항목은 한 쪽지에 담긴다")
    func sameNoteWithinOneDigest() throws {
        let sut = makeSUT()

        try sut.useCase.execute(from: digest(on: day1, [
            DigestEntity(kind: .person, name: "김 대리", facts: [fact("하나")]),
            DigestEntity(kind: .person, name: "김대리님", facts: [fact("둘")]),
        ]))

        #expect(sut.wiki.stored.count == 1)
        #expect(sut.wiki.stored[0].facts.map(\.text) == ["하나", "둘"])
    }

    @Test("지운 이름 목록에 있는 이름은 건너뛴다")
    func ignoredNamesAreSkipped() throws {
        let sut = makeSUT()
        try sut.wiki.addIgnoredKey(WikiNaming.key(for: "박 과장"))

        try sut.useCase.execute(from: digest(on: day1, [
            DigestEntity(kind: .person, name: "박 과장님", facts: [fact("지운 사람")]),
            DigestEntity(kind: .person, name: "김 대리", facts: [fact("남는 사람")]),
        ]))

        #expect(sut.wiki.stored.map(\.name) == ["김 대리"])
    }

    @Test("쪽지 내용이 없는 정리는 아무것도 바꾸지 않는다")
    func noEntitiesNoChange() throws {
        let sut = makeSUT()
        try sut.useCase.execute(from: digest(on: day1, []))
        #expect(sut.wiki.stored.isEmpty)
    }

    @Test("사실이 하나도 없는 항목은 쪽지로 만들지 않는다")
    func entityWithoutFactsIsIgnored() throws {
        let sut = makeSUT()
        try sut.useCase.execute(from: digest(on: day1, [DigestEntity(kind: .person, name: "김 대리", facts: [])]))
        #expect(sut.wiki.stored.isEmpty)
    }

    @Test("쪽지를 저장하다 실패해도 하루 정리는 그대로 저장된다")
    func wikiFailureDoesNotBlockTheDigest() async throws {
        let recording = Fixtures.recording(at: Fixtures.date(2026, 11, 4, 9), status: .completed)
        let recordings = InMemoryRecordingRepository([recording])
        let transcripts = InMemoryTranscriptRepository()
        try transcripts.save(Transcript(
            recordingID: recording.id, language: "ko",
            segments: [TranscriptSegment(start: 0, end: 3, text: "내용")], createdAt: recording.createdAt
        ), for: recording)
        let digests = InMemoryDigestRepository()
        let generator = FakeDigestGenerator()
        generator.result = .success(DigestContent(
            diary: "일기", todos: [], decisions: [],
            entities: [DigestEntity(kind: .person, name: "김 대리", facts: [fact("말했다")])]
        ))
        let wiki = InMemoryWikiRepository()
        wiki.saveError = CocoaError(.fileWriteNoPermission)
        let useCase = GenerateDailyDigestUseCase(
            recordings: recordings, transcripts: transcripts, digests: digests, generator: generator,
            wiki: UpdateWikiUseCase(wiki: wiki),
            calendar: Fixtures.seoulCalendar, now: { Fixtures.date(2026, 11, 4, 23, 0) }
        )

        let result = try await useCase.execute(on: Fixtures.date(2026, 11, 4))

        #expect(digests.items[result.date]?.diary == "일기")
        #expect(wiki.stored.isEmpty)
    }

    @Test("하루 정리를 만들면 쪽지도 함께 채워진다")
    func generatingADigestFillsTheWiki() async throws {
        let recording = Fixtures.recording(at: Fixtures.date(2026, 11, 4, 9), status: .completed)
        let recordings = InMemoryRecordingRepository([recording])
        let transcripts = InMemoryTranscriptRepository()
        try transcripts.save(Transcript(
            recordingID: recording.id, language: "ko",
            segments: [TranscriptSegment(start: 0, end: 3, text: "내용")], createdAt: recording.createdAt
        ), for: recording)
        let generator = FakeDigestGenerator()
        generator.result = .success(DigestContent(
            diary: "일기", todos: [], decisions: [],
            entities: [DigestEntity(kind: .project, name: "가을 행사", facts: [fact("장소를 정했다")])]
        ))
        let wiki = InMemoryWikiRepository()
        let useCase = GenerateDailyDigestUseCase(
            recordings: recordings, transcripts: transcripts, digests: InMemoryDigestRepository(), generator: generator,
            wiki: UpdateWikiUseCase(wiki: wiki),
            calendar: Fixtures.seoulCalendar, now: { Fixtures.date(2026, 11, 4, 23, 0) }
        )

        try await useCase.execute(on: Fixtures.date(2026, 11, 4))

        #expect(wiki.stored.map(\.name) == ["가을 행사"])
        #expect(wiki.stored[0].facts[0].date == Fixtures.date(2026, 11, 4))
    }
}

@Suite("MarkdownWikiFormatter")
struct MarkdownWikiFormatterTests {
    private let recordingID = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
    private var formatter: MarkdownWikiFormatter { MarkdownWikiFormatter(timeZone: Fixtures.seoul) }

    private func note(
        kind: DigestEntityKind = .person,
        name: String = "김 대리",
        aliases: [String] = [],
        facts: [WikiFact]
    ) -> WikiNote {
        WikiNote(kind: kind, name: name, aliases: aliases, facts: facts, updatedAt: Fixtures.date(2026, 11, 11, 22, 0))
    }

    @Test("front matter와 날짜별 사실 목록을 쓰고 줄 끝에 출처 링크를 붙인다")
    func formatsNote() {
        let markdown = formatter.format(
            note(aliases: ["대리"], facts: [
                WikiFact(date: Fixtures.date(2026, 11, 4), text: "견적서를 보내기로 했다", source: DigestSource(recordingID: recordingID, time: 75)),
                WikiFact(date: Fixtures.date(2026, 11, 4), text: "회식을 제안했다", source: DigestSource(recordingID: recordingID, time: nil)),
                WikiFact(date: Fixtures.date(2026, 11, 11), text: "새 거래처 이야기를 꺼냈다", source: DigestSource(recordingID: recordingID, time: 192)),
            ]),
            others: []
        )

        #expect(markdown.hasPrefix("---\ntype: person\nname: 김 대리\naliases: [대리]\nupdated: 2026-11-11\n---\n"))
        #expect(markdown.contains("# 김 대리"))
        #expect(markdown.contains("## 2026-11-04\n\n- 견적서를 보내기로 했다 [[11111111-2222-3333-4444-555555555555|01:15]]"))
        #expect(markdown.contains("- 회식을 제안했다 [[11111111-2222-3333-4444-555555555555|녹음]]"))
        #expect(markdown.contains("## 2026-11-11\n\n- 새 거래처 이야기를 꺼냈다 [[11111111-2222-3333-4444-555555555555|03:12]]"))
    }

    @Test("다른 쪽지의 이름이 사실에 나오면 그 쪽지로 이어지는 링크로 바꾼다")
    func linksToOtherNotes() {
        let person = note(facts: [
            WikiFact(date: Fixtures.date(2026, 11, 4), text: "가을 행사 장소를 알려 줬다", source: DigestSource(recordingID: recordingID, time: 5)),
        ])
        let project = note(kind: .project, name: "가을 행사", facts: [])

        let markdown = formatter.format(person, others: [project, person])

        #expect(markdown.contains("- [[Projects/가을 행사|가을 행사]] 장소를 알려 줬다 [[11111111"))
        #expect(!markdown.contains("[[People/김 대리"))
    }

    @Test("사실 안의 줄바꿈은 한 줄로 만든다")
    func singleLineFacts() {
        let markdown = formatter.format(
            note(facts: [WikiFact(date: Fixtures.date(2026, 11, 4), text: "첫 줄\n둘째 줄", source: DigestSource(recordingID: recordingID, time: 1))]),
            others: []
        )
        #expect(markdown.contains("- 첫 줄 둘째 줄 [["))
    }
}

@Suite("FileWikiRepository")
struct FileWikiRepositoryTests {
    private let recordingID = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!

    private func makeRepository() throws -> (FileWikiRepository, URL) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("wiki-\(UUID().uuidString)")
        return (try FileWikiRepository(directory: directory, formatter: MarkdownWikiFormatter(timeZone: Fixtures.seoul)), directory)
    }

    private func note(_ name: String, kind: DigestEntityKind = .person, text: String = "말했다") -> WikiNote {
        WikiNote(
            kind: kind, name: name, aliases: ["별명"],
            facts: [WikiFact(date: Fixtures.date(2026, 11, 4), text: text, source: DigestSource(recordingID: recordingID, time: 75))],
            updatedAt: Fixtures.date(2026, 11, 4, 22, 0)
        )
    }

    @Test("People, Projects 폴더에 json과 md로 저장하고 그대로 읽는다")
    func roundTrip() throws {
        let (repository, directory) = try makeRepository()
        defer { try? FileManager.default.removeItem(at: directory) }
        let person = note("김 대리")
        let project = note("가을 행사", kind: .project)

        try repository.save(person)
        try repository.save(project)

        for path in ["People/김 대리.json", "People/김 대리.md", "Projects/가을 행사.json", "Projects/가을 행사.md"] {
            #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent(path).path), "\(path)")
        }
        let loaded = try repository.notes()
        #expect(Set(loaded.map(\.name)) == ["김 대리", "가을 행사"])
        #expect(loaded.first { $0.name == "김 대리" } == person)
    }

    @Test("같은 쪽지를 다시 저장하면 덮어쓴다")
    func saveOverwrites() throws {
        let (repository, directory) = try makeRepository()
        defer { try? FileManager.default.removeItem(at: directory) }

        try repository.save(note("김 대리", text: "처음"))
        try repository.save(note("김 대리", text: "다시"))

        let loaded = try repository.notes()
        #expect(loaded.count == 1)
        #expect(loaded[0].facts.map(\.text) == ["다시"])
        let markdown = try String(contentsOf: directory.appendingPathComponent("People/김 대리.md"), encoding: .utf8)
        #expect(markdown.contains("다시"))
        #expect(!markdown.contains("처음"))
    }

    @Test("쪽지를 지우면 json과 md가 함께 사라진다")
    func deleteRemovesBothFiles() throws {
        let (repository, directory) = try makeRepository()
        defer { try? FileManager.default.removeItem(at: directory) }
        let person = note("김 대리")
        try repository.save(person)

        try repository.delete(person)

        #expect(try repository.notes().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent("People/김 대리.md").path))
    }

    @Test("파일 이름에 쓸 수 없는 글자는 바꾸되 쪽지 이름은 그대로 읽힌다")
    func unsafeNames() throws {
        let (repository, directory) = try makeRepository()
        defer { try? FileManager.default.removeItem(at: directory) }
        let tricky = note("A/B: ../C")

        try repository.save(tricky)

        let people = try FileManager.default.contentsOfDirectory(atPath: directory.appendingPathComponent("People").path)
        #expect(people.allSatisfy { !$0.contains("/") && !$0.hasPrefix(".") })
        #expect(!FileManager.default.fileExists(atPath: directory.deletingLastPathComponent().appendingPathComponent("C.md").path))
        #expect(try repository.notes().map(\.name) == ["A/B: ../C"])
    }

    @Test("지운 이름 목록은 저장했다가 다시 열어도 남는다")
    func ignoredKeysPersist() throws {
        let (repository, directory) = try makeRepository()
        defer { try? FileManager.default.removeItem(at: directory) }

        try repository.addIgnoredKey("김대리")
        try repository.addIgnoredKey("김대리")

        let reopened = try FileWikiRepository(directory: directory)
        #expect(try reopened.ignoredKeys() == ["김대리"])
        #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("ignored.json").path))
    }

    @Test("읽을 수 없는 파일이 있어도 나머지 쪽지는 읽힌다")
    func corruptNoteIsSkipped() throws {
        let (repository, directory) = try makeRepository()
        defer { try? FileManager.default.removeItem(at: directory) }
        try repository.save(note("김 대리"))
        try Data("not json".utf8).write(to: directory.appendingPathComponent("People/깨짐.json"))

        #expect(try repository.notes().map(\.name) == ["김 대리"])
    }

    @Test("쪽지가 없으면 빈 목록이고 지운 이름 목록도 비어 있다")
    func emptyWiki() throws {
        let (repository, directory) = try makeRepository()
        defer { try? FileManager.default.removeItem(at: directory) }
        #expect(try repository.notes().isEmpty)
        #expect(try repository.ignoredKeys().isEmpty)
    }
}
