import Foundation
import Testing
@testable import Malmungchi

@Suite("질문에 맞는 구간 고르기")
struct SegmentSelectorTests {
    /// 2026-12-09 수요일 정오. 주는 일요일에 시작한다.
    private let now = Fixtures.date(2026, 12, 9, 12)

    private func source(
        _ date: Date, _ texts: [String]
    ) -> (recording: Recording, segments: [TranscriptSegment]) {
        let segments = texts.enumerated().map { index, text in
            TranscriptSegment(start: Double(index * 10), end: Double(index * 10 + 9), text: text)
        }
        return (Fixtures.recording(at: date), segments)
    }

    private func select(
        _ question: String,
        _ sources: [(recording: Recording, segments: [TranscriptSegment])],
        maxCharacters: Int = 12_000
    ) -> [QuestionExcerpt] {
        SegmentSelector(calendar: Fixtures.seoulCalendar, maxCharacters: maxCharacters)
            .select(question: question, from: sources, now: now)
    }

    @Test("기간 표현을 해석하고 질문에서 뺀다", arguments: [
        ("오늘", (12, 9), (12, 10)),
        ("어제", (12, 8), (12, 9)),
        ("그저께", (12, 7), (12, 8)),
        ("이번 주", (12, 6), (12, 13)),
        ("지난주", (11, 29), (12, 6)),
        ("이번 달", (12, 1), (13, 1)),
        ("지난달", (11, 1), (12, 1)),
    ])
    func periods(word: String, from: (Int, Int), to: (Int, Int)) throws {
        let parsed = QuestionPeriod.parse("\(word) 회의 뭐였지", now: now, calendar: Fixtures.seoulCalendar)

        let interval = try #require(parsed.interval)
        #expect(interval.start == Fixtures.date(2026, from.0, from.1))
        #expect(interval.end == Fixtures.date(2026, to.0, to.1))
        #expect(!parsed.remainder.contains(word))
        #expect(parsed.remainder.contains("회의"))
    }

    @Test("기간 표현이 없으면 질문을 그대로 둔다")
    func noPeriod() {
        let parsed = QuestionPeriod.parse("견적 언제야", now: now, calendar: Fixtures.seoulCalendar)
        #expect(parsed.interval == nil)
        #expect(parsed.remainder == "견적 언제야")
    }

    @Test("조사가 붙은 단어로도 찾고 앞뒤 구간을 함께 담는다")
    func particlesAndNeighbors() {
        let picked = select("일정을 알려 줘", [
            source(Fixtures.date(2026, 12, 1), ["하나", "둘", "출시 일정 정했어요", "넷", "다섯"]),
        ])

        #expect(picked.map(\.segment.text) == ["둘", "출시 일정 정했어요", "넷"])
        #expect(picked.map(\.number) == [1, 2, 3])
    }

    @Test("겹치는 앞뒤 구간은 한 번만 담고 시간 순으로 돌려준다")
    func mergesAndSorts() {
        let picked = select("견적", [
            source(Fixtures.date(2026, 12, 2), ["견적 두 번째"]),
            source(Fixtures.date(2026, 12, 1), ["견적 하나", "견적 둘"]),
        ])

        #expect(picked.map(\.segment.text) == ["견적 하나", "견적 둘", "견적 두 번째"])
    }

    @Test("기간 밖의 녹음은 보지 않는다")
    func filtersByPeriod() {
        let picked = select("지난주 견적", [
            source(Fixtures.date(2026, 12, 1), ["견적 지난주"]),
            source(Fixtures.date(2026, 12, 8), ["견적 이번 주"]),
        ])

        #expect(picked.map(\.segment.text) == ["견적 지난주"])
    }

    @Test("상한까지만 담되 점수가 높은 구간을 먼저 담는다")
    func respectsLimit() {
        let picked = select("견적서 마감", [
            source(Fixtures.date(2026, 12, 8), ["마감 얘기"]),
            source(Fixtures.date(2026, 12, 1), ["견적서 마감"]),
        ], maxCharacters: 7)

        #expect(picked.map(\.segment.text) == ["견적서 마감"])
    }

    @Test("상한보다 긴 구간은 건너뛰고 나머지를 담는다")
    func skipsOversizedSegment() {
        let picked = select("견적", [
            source(Fixtures.date(2026, 12, 8), [String(repeating: "견적 ", count: 20)]),
            source(Fixtures.date(2026, 12, 1), ["견적 짧게"]),
        ], maxCharacters: 10)

        #expect(picked.map(\.segment.text) == ["견적 짧게"])
    }

    @Test("질문하는 말투는 점수에 넣지 않는다")
    func ignoresQuestionWords() {
        let picked = select("뭐였지 언제까지랬지 어떻게 했더라", [
            source(Fixtures.date(2026, 12, 1), ["언제까지 어떻게 했는지 뭐였더라"]),
        ])

        #expect(picked.isEmpty)
    }

    @Test("관련 구간이 없으면 비어 있다")
    func nothingRelevant() {
        #expect(select("연봉", [source(Fixtures.date(2026, 12, 1), ["점심 메뉴"])]).isEmpty)
    }

    @Test("기간만 물으면 그 기간의 최신 녹음부터 담는다")
    func periodOnly() {
        let picked = select("지난주에 뭐 했지?", [
            source(Fixtures.date(2026, 11, 30), ["월요일 일"]),
            source(Fixtures.date(2026, 12, 4), ["금요일 일"]),
            source(Fixtures.date(2026, 12, 8), ["이번 주 일"]),
        ], maxCharacters: 6)

        #expect(picked.map(\.segment.text) == ["금요일 일"])
    }
}
