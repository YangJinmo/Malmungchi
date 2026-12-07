import Foundation
import Observation

@MainActor
@Observable
final class AskViewModel {
    var question = ""
    private(set) var outcome: AskOutcome?
    private(set) var isAsking = false
    private(set) var errorMessage: String?

    private let askRecords: AskRecordsUseCase

    init(askRecords: AskRecordsUseCase) {
        self.askRecords = askRecords
    }

    var canAsk: Bool {
        !isAsking && !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 새로 물으면 이전 답과 오류는 지운다.
    func ask() async {
        guard canAsk else { return }
        isAsking = true
        outcome = nil
        errorMessage = nil
        defer { isAsking = false }
        do {
            outcome = try await askRecords.execute(question: question)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
