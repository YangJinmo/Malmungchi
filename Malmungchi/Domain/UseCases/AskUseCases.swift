import Foundation

enum AskOutcome: Equatable, Sendable {
    /// 관련 구간이 없어 LLM을 부르지 않았다.
    case noRelevantRecords
    /// 구간을 보냈지만 답을 찾지 못했다.
    case notFound(sentCount: Int)
    case answered(text: String, sources: [QuestionExcerpt], sentCount: Int)
}

/// 질문에 맞는 받아쓰기 구간을 근거로 답한다.
struct AskRecordsUseCase {
    let recordings: RecordingRepository
    let transcripts: TranscriptRepository
    let answerer: QuestionAnswering
    var selector = SegmentSelector()
    var now: () -> Date = Date.init

    /// 기기에서 관련 구간을 고른 뒤, 있을 때만 LLM에 묻는다.
    func execute(question: String) async throws -> AskOutcome {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else { return .noRelevantRecords }

        let sources = try recordings.fetchAll().compactMap { recording -> (recording: Recording, segments: [TranscriptSegment])? in
            // 받아쓰기 파일 하나가 깨져도 나머지로 답한다.
            guard let transcript = try? transcripts.transcript(for: recording.id) else { return nil }
            return (recording, transcript.segments)
        }

        let today = now()
        let excerpts = selector.select(question: question, from: sources, now: today)
        guard !excerpts.isEmpty else { return .noRelevantRecords }

        let reply = try await answerer.answer(QuestionInput(question: question, today: today, excerpts: excerpts))
        let answer = reply.answer.trimmingCharacters(in: .whitespacesAndNewlines)
        // 근거 없는 답은 보여 주지 않는다.
        let cited = excerpts.filter { reply.sources.contains($0.number) }
        guard reply.found, !answer.isEmpty, !cited.isEmpty else { return .notFound(sentCount: excerpts.count) }
        return .answered(text: answer, sources: cited, sentCount: excerpts.count)
    }
}
