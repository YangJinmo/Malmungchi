import Foundation
import Testing
@testable import Malmungchi

@Suite("기록에 질문하기")
struct AskRecordsTests {
    private let call = Fixtures.recording(at: Fixtures.date(2026, 12, 1), title: "견적 통화")
    private let broken = Fixtures.recording(at: Fixtures.date(2026, 12, 2))

    private func makeUseCase(_ answerer: FakeQuestionAnswerer) throws -> AskRecordsUseCase {
        let transcripts = PartlyBrokenTranscriptRepository()
        transcripts.brokenID = broken.id
        try transcripts.save(
            Transcript(
                recordingID: call.id,
                language: "ko",
                segments: [
                    TranscriptSegment(start: 0, end: 4, text: "안녕하세요."),
                    TranscriptSegment(start: 5, end: 9, text: "견적서는 금요일까지 보낼게요."),
                ],
                createdAt: call.createdAt
            ),
            for: call
        )
        return AskRecordsUseCase(
            recordings: InMemoryRecordingRepository([call, broken]),
            transcripts: transcripts,
            answerer: answerer,
            selector: SegmentSelector(calendar: Fixtures.seoulCalendar),
            now: { Fixtures.date(2026, 12, 9) }
        )
    }

    @Test("답과 근거 구간, 보낸 개수를 돌려준다. 깨진 받아쓰기는 건너뛴다")
    func answered() async throws {
        let answerer = FakeQuestionAnswerer(QuestionReply(found: true, answer: "금요일이에요.", sources: [2]))
        let outcome = try await makeUseCase(answerer).execute(question: " 견적서 언제까지랬지? ")

        guard case .answered(let text, let sources, let sentCount) = outcome else {
            Issue.record("답이 있어야 해요: \(outcome)")
            return
        }
        #expect(text == "금요일이에요.")
        #expect(sources.map(\.segment.start) == [5])
        #expect(sources.first?.recording.id == call.id)
        #expect(sentCount == 2)
        #expect(answerer.inputs.first?.question == "견적서 언제까지랬지?")
    }

    @Test("빈 질문이나 관련 없는 질문은 LLM을 부르지 않는다", arguments: ["", "   ", "연봉"])
    func doesNotCall(question: String) async throws {
        let answerer = FakeQuestionAnswerer()
        let outcome = try await makeUseCase(answerer).execute(question: question)

        #expect(outcome == .noRelevantRecords)
        #expect(answerer.inputs.isEmpty)
    }

    @Test("없는 출처 번호는 버리고, 근거가 남지 않으면 못 찾은 것으로 본다")
    func dropsUnknownSources() async throws {
        let partly = FakeQuestionAnswerer(QuestionReply(found: true, answer: "금요일", sources: [9, 2, 2]))
        let first = try await makeUseCase(partly).execute(question: "견적서")
        guard case .answered(_, let sources, _) = first else {
            Issue.record("답이 있어야 해요: \(first)")
            return
        }
        #expect(sources.map(\.number) == [2])

        let none = FakeQuestionAnswerer(QuestionReply(found: true, answer: "지어낸 답", sources: [9]))
        #expect(try await makeUseCase(none).execute(question: "견적서") == .notFound(sentCount: 2))
    }

    @Test("모델이 못 찾았다고 하면 못 찾은 것으로 본다")
    func notFound() async throws {
        let answerer = FakeQuestionAnswerer(QuestionReply(found: false, answer: "", sources: []))
        #expect(try await makeUseCase(answerer).execute(question: "견적서") == .notFound(sentCount: 2))
    }
}
