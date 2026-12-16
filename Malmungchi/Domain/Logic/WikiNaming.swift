import Foundation

/// 위키 쪽지의 이름을 다듬고 같은 이름인지 비교하는 규칙.
enum WikiNaming {
    private static let honorific = "님"

    /// 이름을 비교할 때 쓰는 열쇠. 공백과 대소문자 차이, 끝의 호칭 "님"을 무시한다.
    /// 호칭만 있는 이름("님")은 그대로 둔다. 비어 있으면 빈 문자열.
    static func key(for name: String) -> String {
        let compact = name.filter { !$0.isWhitespace }.lowercased()
        return stripHonorific(compact)
    }

    /// 쪽지 제목으로 보여 줄 이름. 공백을 한 칸으로 줄이고 끝의 호칭을 뗀다.
    static func displayName(for name: String) -> String {
        let collapsed = name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return stripHonorific(collapsed)
    }

    /// 파일 이름으로 쓸 수 있게 다듬는다. 경로를 가리키는 글자와 맨 앞의 점은 쓰지 않는다.
    static func fileName(for name: String) -> String {
        let forbidden = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters)
        var cleaned = String(String.UnicodeScalarView(name.unicodeScalars.map { forbidden.contains($0) ? "-" : $0 }))
        cleaned = cleaned.trimmingCharacters(in: .whitespaces)
        while cleaned.hasPrefix(".") { cleaned.removeFirst() }
        cleaned = String(cleaned.prefix(100)).trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? "_" : cleaned
    }

    private static func stripHonorific(_ text: String) -> String {
        guard text.hasSuffix(honorific), text.count > honorific.count else { return text }
        return String(text.dropLast(honorific.count)).trimmingCharacters(in: .whitespaces)
    }
}
