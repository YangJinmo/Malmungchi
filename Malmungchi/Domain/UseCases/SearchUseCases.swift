import Foundation

/// 검색에 걸린 녹음 하나.
struct SearchResult: Identifiable, Equatable, Sendable {
    let recording: Recording
    /// 검색어가 들어 있는 받아쓰기 구간. 제목만 맞았으면 비어 있다.
    let matches: [TranscriptSegment]

    var id: UUID { recording.id }
}

/// 제목과 받아쓰기에서 검색한다. 기기 안에서만 처리한다.
struct SearchRecordingsUseCase {
    let recordings: RecordingRepository
    let transcripts: TranscriptRepository

    /// 공백으로 나눈 단어가 모두 들어 있는 제목·구간을 최신 녹음부터 돌려준다. 대소문자는 가리지 않는다.
    func execute(query: String) throws -> [SearchResult] {
        let terms = query.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !terms.isEmpty else { return [] }

        func matches(_ text: String) -> Bool {
            terms.allSatisfy { text.localizedStandardContains($0) }
        }

        return try recordings.fetchAll().compactMap { recording in
            // 받아쓰기 파일 하나가 깨져도 나머지는 검색되게 한다.
            let transcript = try? transcripts.transcript(for: recording.id)
            let segments = transcript?.segments.filter { matches($0.text) } ?? []
            guard !segments.isEmpty || matches(recording.title) else { return nil }
            return SearchResult(recording: recording, matches: segments)
        }
    }
}
