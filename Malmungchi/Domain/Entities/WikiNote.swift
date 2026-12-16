import Foundation

/// 쪽지에 쌓인 사실 한 줄. 어느 날 어느 녹음에서 나온 말인지 되짚을 수 있다.
struct WikiFact: Codable, Hashable, Sendable {
    /// 그 날의 0시
    let date: Date
    let text: String
    let source: DigestSource
}

/// 사람 또는 프로젝트 한 명(한 건)에 대한 위키 쪽지.
struct WikiNote: Codable, Hashable, Sendable {
    let kind: DigestEntityKind
    var name: String
    /// 같은 대상을 달리 부르는 이름. 이 이름으로 나와도 이 쪽지로 간다.
    var aliases: [String]
    /// 날짜 순. 같은 날 안에서는 쌓인 순서.
    var facts: [WikiFact]
    var updatedAt: Date
}
