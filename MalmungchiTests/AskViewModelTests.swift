import Foundation
import Testing
@testable import Malmungchi

/// `release()`를 부를 때까지 답을 미룬다.
private final class GatedAnswerer: QuestionAnswering, @unchecked Sendable {
    private(set) var callCount = 0
    private var continuation: CheckedContinuation<Void, Never>?

    @MainActor
    func answer(_ input: QuestionInput) async throws -> QuestionReply {
        callCount += 1
        await withCheckedContinuation { continuation = $0 }
        return QuestionReply(found: true, answer: "답", sources: [1])
    }

    @MainActor
    func release() {
        continuation?.resume()
        continuation = nil
    }
}

@MainActor
@Suite("AskViewModel")
struct AskViewModelTests {
    private func makeViewModel(_ answerer: QuestionAnswering) throws -> AskViewModel {
        let recording = Fixtures.recording(at: Fixtures.date(2026, 12, 1))
        let transcripts = InMemoryTranscriptRepository()
        try transcripts.save(
            Transcript(
                recordingID: recording.id,
                language: "ko",
                segments: [TranscriptSegment(start: 0, end: 4, text: "견적서는 금요일까지예요.")],
                createdAt: recording.createdAt
            ),
            for: recording
        )
        return AskViewModel(askRecords: AskRecordsUseCase(
            recordings: InMemoryRecordingRepository([recording]),
            transcripts: transcripts,
            answerer: answerer
        ))
    }

    @Test("빈 질문은 물을 수 없다")
    func emptyQuestion() throws {
        let viewModel = try makeViewModel(FakeQuestionAnswerer())
        #expect(!viewModel.canAsk)
        viewModel.question = "  "
        #expect(!viewModel.canAsk)
        viewModel.question = "견적서"
        #expect(viewModel.canAsk)
    }

    @Test("물으면 답을 보여 준다")
    func answers() async throws {
        let viewModel = try makeViewModel(FakeQuestionAnswerer())
        viewModel.question = "견적서"
        await viewModel.ask()

        guard case .answered(let text, _, _) = viewModel.outcome else {
            Issue.record("답이 있어야 해요")
            return
        }
        #expect(text == "금요일이에요.")
        #expect(!viewModel.isAsking)
        #expect(viewModel.errorMessage == nil)
    }

    @Test("실패하면 이유를 보여 주고 이전 답은 지운다")
    func failure() async throws {
        let answerer = FakeQuestionAnswerer()
        let viewModel = try makeViewModel(answerer)
        viewModel.question = "견적서"
        await viewModel.ask()

        answerer.result = .failure(QuestionError.missingAPIKey)
        await viewModel.ask()

        #expect(viewModel.outcome == nil)
        #expect(viewModel.errorMessage == QuestionError.missingAPIKey.errorDescription)
        #expect(!viewModel.isAsking)
    }

    @Test("묻는 중에 다시 물어도 한 번만 보낸다")
    func ignoresWhileAsking() async throws {
        let answerer = GatedAnswerer()
        let viewModel = try makeViewModel(answerer)
        viewModel.question = "견적서"

        let first = Task { await viewModel.ask() }
        while answerer.callCount == 0 { await Task.yield() }
        #expect(viewModel.isAsking)
        #expect(!viewModel.canAsk)
        await viewModel.ask()
        #expect(answerer.callCount == 1)

        answerer.release()
        await first.value
        #expect(!viewModel.isAsking)
    }
}
