import Foundation

/// 검색어를 두 글자씩 쪼갠 조각. 앱의 질문하기와 같은 방식이라 "견적서를"에도 "견적서"가 걸린다.
enum TextGrams {
    /// 한 글자로 남은 조사는 어디에나 걸려서 뺀다.
    private static let particles = "에은는이가을를도의로"

    static func grams(in text: String) -> Set<String> {
        var grams: Set<String> = []
        for word in text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
            let characters = Array(word)
            if characters.count == 1 {
                if !particles.contains(characters[0]) { grams.insert(String(characters[0])) }
            } else {
                for index in 0..<(characters.count - 1) {
                    grams.insert(String(characters[index...(index + 1)]))
                }
            }
        }
        return grams
    }
}

/// `yyyy-MM-dd` 날짜 문자열 검사. 달력에 있는 날짜만 통과한다.
enum DayString {
    static func isValid(_ text: String) -> Bool {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) else { return false }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let components = DateComponents(year: year, month: month, day: day)
        guard let date = calendar.date(from: components) else { return false }
        let back = calendar.dateComponents([.year, .month, .day], from: date)
        return back.year == year && back.month == month && back.day == day
    }
}
