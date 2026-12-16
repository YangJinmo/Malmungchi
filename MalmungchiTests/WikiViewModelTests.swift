import Foundation
import Testing
@testable import Malmungchi

@MainActor
@Suite("WikiViewModel")
struct WikiViewModelTests {
    private func note(_ kind: DigestEntityKind, _ name: String, recordingID: UUID = UUID(), updated: Int = 1) -> WikiNote {
        WikiNote(
            kind: kind,
            name: name,
            aliases: [],
            facts: [WikiFact(date: Fixtures.date(2026, 12, 1), text: "견적서 금요일", source: DigestSource(recordingID: recordingID, time: 12))],
            updatedAt: Fixtures.date(2026, 12, updated)
        )
    }

    private func makeSUT(
        notes: [WikiNote] = [],
        recordings: [Recording] = []
    ) throws -> (viewModel: WikiViewModel, wiki: InMemoryWikiRepository) {
        let wiki = InMemoryWikiRepository()
        for note in notes { try wiki.save(note) }
        let viewModel = WikiViewModel(wiki: wiki, recordings: InMemoryRecordingRepository(recordings))
        return (viewModel, wiki)
    }

    @Test("사람과 프로젝트로 나누고 최근에 갱신된 쪽지가 앞에 온다")
    func splitsAndSorts() throws {
        let sut = try makeSUT(notes: [
            note(.person, "김대리", updated: 1),
            note(.person, "박과장", updated: 5),
            note(.project, "리뉴얼"),
        ])
        sut.viewModel.load()
        #expect(sut.viewModel.people.map(\.name) == ["박과장", "김대리"])
        #expect(sut.viewModel.projects.map(\.name) == ["리뉴얼"])
    }

    @Test("쪽지를 지우면 목록에서 빠지고, 같은 이름은 다시 만들지 않도록 무시 목록에 올린다")
    func deleteAddsIgnoredKey() throws {
        let target = note(.person, "김 대리님")
        let sut = try makeSUT(notes: [target])
        sut.viewModel.load()

        sut.viewModel.delete(target)

        #expect(sut.viewModel.people.isEmpty)
        #expect(sut.wiki.stored.isEmpty)
        #expect(sut.wiki.ignored == [WikiNaming.key(for: "김 대리님")])
    }

    @Test("저장소를 읽지 못하면 오류 문구를 보여준다")
    func loadFailureShowsMessage() throws {
        let sut = try makeSUT()
        sut.wiki.readError = StubError()
        sut.viewModel.load()
        #expect(sut.viewModel.errorMessage != nil)
    }

    @Test("사실의 출처 녹음이 있으면 그 지점으로 가는 값을 주고, 지워진 녹음이면 nil")
    func resolvesSource() throws {
        let recording = Fixtures.recording(at: Fixtures.date(2026, 12, 1))
        let found = note(.person, "김대리", recordingID: recording.id)
        let missing = note(.person, "박과장", recordingID: UUID())
        let sut = try makeSUT(notes: [found, missing], recordings: [recording])

        let hit = sut.viewModel.sourceHit(for: found.facts[0])
        #expect(hit?.recording.id == recording.id)
        #expect(hit?.startTime == 12)
        #expect(sut.viewModel.sourceHit(for: missing.facts[0]) == nil)
    }
}
