import Foundation
import Observation

@MainActor
@Observable
final class AskViewModel {
    var question = ""
    private(set) var outcome: AskOutcome?
    private(set) var isAsking = false
    private(set) var errorMessage: String?
    /// Claude로 보내기 전에 동의를 물어야 할 때 true. 화면이 닫으면 false가 된다.
    var isAskingConsent = false

    private let askRecords: AskRecordsUseCase
    private let settings: AppSettings

    init(askRecords: AskRecordsUseCase, settings: AppSettings) {
        self.askRecords = askRecords
        self.settings = settings
    }

    var canAsk: Bool {
        !isAsking && !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 새로 물으면 이전 답과 오류는 지운다.
    /// Claude로 보내는 데 동의하지 않았으면 보내지 않고 동의부터 묻는다.
    func ask() async {
        guard canAsk else { return }
        guard settings.sharesTextWithClaude else {
            isAskingConsent = true
            return
        }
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

    /// 동의 화면에서 동의하면 기억해 두고 바로 묻는다.
    func agreeAndAsk() async {
        settings.sharesTextWithClaude = true
        isAskingConsent = false
        await ask()
    }
}
