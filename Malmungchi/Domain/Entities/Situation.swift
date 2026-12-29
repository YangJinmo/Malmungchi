import Foundation

/// 녹음이 어떤 상황에서 나왔는지. 하루 정리를 만들 때 Claude가 제안하고, 사용자가 고칠 수 있다.
enum Situation: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    /// 병원 진료, 약국 상담
    case hospital
    /// 회의, 미팅
    case meeting
    /// 전화 통화
    case call
    /// 일상 대화, 혼잣말 메모
    case daily
    case other

    var id: String { rawValue }

    /// 화면에 보이는 이름
    var label: String {
        switch self {
        case .hospital: return "병원"
        case .meeting: return "회의·미팅"
        case .call: return "통화"
        case .daily: return "일상"
        case .other: return "기타"
        }
    }

    /// SF Symbols 이름
    var symbolName: String {
        switch self {
        case .hospital: return "cross.case"
        case .meeting: return "person.3"
        case .call: return "phone"
        case .daily: return "sun.max"
        case .other: return "ellipsis.circle"
        }
    }
}
