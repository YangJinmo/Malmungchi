import Foundation

/// 질문의 근거로 고른 받아쓰기 구간 하나.
struct QuestionExcerpt: Equatable, Sendable {
    /// 1부터 매긴 번호. LLM이 출처를 가리킬 때 쓴다.
    let number: Int
    /// 어느 녹음인지. 제목·id·파일 이름은 LLM에 보내지 않는다.
    let recording: Recording
    let segment: TranscriptSegment
}
