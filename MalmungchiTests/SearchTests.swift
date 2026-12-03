import Foundation
import Testing
@testable import Malmungchi

@MainActor
@Suite("기록 검색")
struct SearchTests {
    private let older = Fixtures.recording(at: Fixtures.date(2026, 11, 1), title: "견적 통화")
    private let newer = Fixtures.recording(at: Fixtures.date(2026, 11, 2), title: "산책 메모")

    private func makeUseCase() throws -> SearchRecordingsUseCase {
        let transcripts = InMemoryTranscriptRepository()
        try transcripts.save(
            Transcript(
                recordingID: newer.id,
                language: "ko",
                segments: [
                    TranscriptSegment(start: 0, end: 4, text: "안녕하세요."),
                    TranscriptSegment(start: 5, end: 9, text: "다음 주 월요일에 Kim 팀장과 통화해요."),
                ],
                createdAt: newer.createdAt
            ),
            for: newer
        )
        return SearchRecordingsUseCase(
            recordings: InMemoryRecordingRepository([older, newer]),
            transcripts: transcripts
        )
    }

    @Test("받아쓰기에서 맞는 구간만 돌려준다")
    func matchesSegments() throws {
        let results = try makeUseCase().execute(query: "월요일")
        #expect(results.map(\.recording.id) == [newer.id])
        #expect(results.first?.matches.map(\.start) == [5])
    }

    @Test("제목만 맞으면 구간 없이 돌려준다")
    func matchesTitle() throws {
        let results = try makeUseCase().execute(query: "견적")
        #expect(results.map(\.recording.id) == [older.id])
        #expect(results.first?.matches.isEmpty == true)
    }

    @Test("여러 단어는 모두 들어 있어야 하고 대소문자는 가리지 않는다")
    func allTerms() throws {
        let useCase = try makeUseCase()
        #expect(try useCase.execute(query: "kim 월요일").count == 1)
        #expect(try useCase.execute(query: "kim 화요일").isEmpty)
    }

    @Test("빈 검색어는 결과가 없다")
    func emptyQuery() throws {
        #expect(try makeUseCase().execute(query: "  ").isEmpty)
    }

    @Test("검색하기 전에는 결과 없음을 알리지 않는다")
    func noResultsOnlyAfterSearch() throws {
        let viewModel = SearchViewModel(searchRecordings: try makeUseCase())
        viewModel.query = "없는말"
        #expect(viewModel.isSearching)
        #expect(!viewModel.hasNoResults)

        viewModel.search()
        #expect(viewModel.hasNoResults)
    }

    @Test("검색 결과의 구간으로 열면 그 위치부터 한 번만 재생한다")
    func detailStartsAtMatch() {
        let player = FakeAudioPlayer()
        let recordings = InMemoryRecordingRepository([newer])
        let transcripts = InMemoryTranscriptRepository()
        let storage = FakeAudioStorage()
        let viewModel = RecordingDetailViewModel(
            recording: newer,
            recordings: recordings,
            fetchTranscript: FetchTranscriptUseCase(transcripts: transcripts),
            transcribeRecording: TranscribeRecordingUseCase(
                recordings: recordings,
                transcripts: transcripts,
                storage: storage,
                transcriber: FakeTranscriber(result: .success(Fixtures.sampleOutput))
            ),
            storage: storage,
            player: player,
            startTime: 5
        )

        viewModel.load()
        #expect(player.isPlaying)
        #expect(viewModel.playbackTime == 5)

        viewModel.pause()
        viewModel.load()
        #expect(!player.isPlaying)
    }
}
