import Foundation

/// 질문과 관련 있는 받아쓰기 구간을 고른다. 기기 안에서만 처리한다.
///
/// 단어를 두 글자씩 쪼개 비교하므로 조사가 붙어도 찾는다. 뜻이 같고 글자가 다른 말은 찾지 못한다.
struct SegmentSelector {
    var calendar: Calendar = .current
    var maxCharacters = 12_000

    /// 이 말로 시작하는 단어는 묻는 말투라서 점수에 넣지 않는다.
    private static let questionPrefixes = [
        "뭐", "무슨", "무엇", "언제", "어디", "누구", "누가", "어떻게", "어떤", "얼마", "몇",
        "했", "알려", "말했", "말한", "얘기", "이야기",
    ]
    private static let questionWords: Set<String> = ["왜", "좀", "그", "내가", "나", "대해", "대한", "줘"]

    private struct Position: Hashable {
        let source: Int
        let segment: Int
    }

    /// - Returns: 녹음 시각, 구간 순으로 정렬해 1부터 번호를 매긴 근거 구간. 관련 구간이 없으면 비어 있다.
    func select(
        question: String,
        from sources: [(recording: Recording, segments: [TranscriptSegment])],
        now: Date
    ) -> [QuestionExcerpt] {
        let period = QuestionPeriod.parse(question, now: now, calendar: calendar)
        // 최신 녹음부터, 구간은 시간 순으로 본다.
        let inRange = sources
            .filter { source in
                guard let interval = period.interval else { return true }
                return source.recording.createdAt >= interval.start && source.recording.createdAt < interval.end
            }
            .sorted { $0.recording.createdAt > $1.recording.createdAt }
            .map { (recording: $0.recording, segments: $0.segments.sorted { $0.start < $1.start }) }

        let grams = Self.grams(in: period.remainder)
        var hits: [(position: Position, score: Int)] = []
        for (sourceIndex, source) in inRange.enumerated() {
            for (segmentIndex, segment) in source.segments.enumerated() {
                let text = segment.text.lowercased()
                let score = grams.count { text.contains($0) }
                if score > 0 { hits.append((Position(source: sourceIndex, segment: segmentIndex), score)) }
            }
        }

        var candidates: [Position]
        if hits.isEmpty {
            // "지난주에 뭐 했지?"처럼 기간만 물으면 그 기간을 담는다.
            guard period.interval != nil else { return [] }
            candidates = inRange.enumerated().flatMap { sourceIndex, source in
                source.segments.indices.map { Position(source: sourceIndex, segment: $0) }
            }
        } else {
            // 점수가 같으면 최신 녹음, 앞 구간이 먼저다.
            let ranked = hits.enumerated().sorted {
                $0.element.score != $1.element.score ? $0.element.score > $1.element.score : $0.offset < $1.offset
            }
            candidates = ranked.flatMap { _, hit in
                [0, -1, 1].map { Position(source: hit.position.source, segment: hit.position.segment + $0) }
            }
        }

        var picked: Set<Position> = []
        var used = 0
        for position in candidates {
            let segments = inRange[position.source].segments
            guard segments.indices.contains(position.segment), !picked.contains(position) else { continue }
            let length = segments[position.segment].text.count
            guard length > 0, used + length <= maxCharacters else { continue }
            picked.insert(position)
            used += length
        }

        // `source`가 클수록 오래된 녹음이다.
        return picked
            .sorted { $0.source != $1.source ? $0.source > $1.source : $0.segment < $1.segment }
            .enumerated()
            .map { offset, position in
                QuestionExcerpt(
                    number: offset + 1,
                    recording: inRange[position.source].recording,
                    segment: inRange[position.source].segments[position.segment]
                )
            }
    }

    private static func grams(in text: String) -> Set<String> {
        let words = text.lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
            .filter { word in
                !questionWords.contains(word) && !questionPrefixes.contains { word.hasPrefix($0) }
            }

        var grams: Set<String> = []
        for word in words {
            let characters = Array(word)
            if characters.count == 1 {
                // 조사처럼 홀로 남은 "에" 따위는 어디에나 걸려서 뺀다.
                if !"에은는이가을를도의로".contains(word) { grams.insert(word) }
            } else {
                for index in 0..<(characters.count - 1) {
                    grams.insert(String(characters[index...(index + 1)]))
                }
            }
        }
        return grams
    }
}
