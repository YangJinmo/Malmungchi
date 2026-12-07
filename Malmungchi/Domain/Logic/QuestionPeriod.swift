import Foundation

/// 질문 속 기간 표현("어제", "지난주")을 날짜 범위로 바꾼다.
enum QuestionPeriod {
    private struct Rule {
        let pattern: String
        let unit: Calendar.Component
        /// 0이면 이번, -1이면 직전
        let offset: Int
    }

    private static let rules = [
        Rule(pattern: "그저께|그제", unit: .day, offset: -2),
        Rule(pattern: "어제", unit: .day, offset: -1),
        Rule(pattern: "오늘", unit: .day, offset: 0),
        Rule(pattern: "지난\\s?주", unit: .weekOfYear, offset: -1),
        Rule(pattern: "이번\\s?주", unit: .weekOfYear, offset: 0),
        Rule(pattern: "지난\\s?달", unit: .month, offset: -1),
        Rule(pattern: "이번\\s?달", unit: .month, offset: 0),
    ]

    /// - Returns: 범위(끝은 포함하지 않음)와 기간 표현을 뺀 질문. 표현이 없으면 범위는 nil.
    static func parse(_ question: String, now: Date, calendar: Calendar) -> (interval: DateInterval?, remainder: String) {
        for rule in rules {
            guard let range = question.range(of: rule.pattern, options: .regularExpression),
                  let moved = calendar.date(byAdding: rule.unit, value: rule.offset, to: now),
                  let interval = calendar.dateInterval(of: rule.unit, for: moved) else { continue }
            return (interval, question.replacingCharacters(in: range, with: " "))
        }
        return (nil, question)
    }
}
