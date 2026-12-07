import Foundation

/// LLM에 보내는 입력. 질문과 고른 구간만 담는다.
struct QuestionInput: Equatable, Sendable {
    let question: String
    let today: Date
    let excerpts: [QuestionExcerpt]
}

struct QuestionReply: Equatable, Sendable {
    /// 구간 안에서 답을 찾았는지
    let found: Bool
    let answer: String
    /// 근거가 된 구간 번호
    let sources: [Int]
}

/// 고른 구간을 근거로 질문에 답한다.
protocol QuestionAnswering {
    func answer(_ input: QuestionInput) async throws -> QuestionReply
}

enum QuestionError: Error, Equatable, LocalizedError {
    case missingAPIKey
    case unauthorized
    case rateLimited
    case refused
    case outputTooLong
    case network(String)
    case requestFailed(status: Int, message: String?)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .missingAPIKey: return "설정에서 Claude API 키를 먼저 입력해 주세요."
        case .unauthorized: return "API 키가 올바르지 않아요. 설정에서 다시 확인해 주세요."
        case .rateLimited: return "요청이 너무 많아요. 잠시 뒤에 다시 시도해 주세요."
        case .refused: return "Claude가 이 질문에는 답하지 않았어요."
        case .outputTooLong: return "답이 너무 길어서 끝까지 받지 못했어요."
        case .network(let message): return "네트워크 문제가 있어요. \(message)"
        case .requestFailed(let status, let message):
            return "답을 받지 못했어요. (\(status)) \(message ?? "")".trimmingCharacters(in: .whitespaces)
        case .invalidResponse: return "답을 읽지 못했어요. 다시 시도해 주세요."
        }
    }
}
