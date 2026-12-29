import Foundation
import Observation

@MainActor
@Observable
final class SettingsViewModel {
    private let settings: AppSettings
    private let apiKeys: APIKeyStoring
    private let folders: ExportFolderStoring
    private let exportKnowledge: ExportKnowledgeUseCase

    var transcriptionModel: TranscriptionModel {
        didSet { settings.transcriptionModel = transcriptionModel }
    }

    /// 받아쓴 글을 Claude로 보내는 동의. 끄면 다음에 보낼 때 다시 묻는다.
    var sharesTextWithClaude: Bool {
        didSet { settings.sharesTextWithClaude = sharesTextWithClaude }
    }

    /// 입력 중인 키. 저장하면 비운다. 저장된 키는 화면에 다시 보여주지 않는다.
    var apiKeyInput = ""
    private(set) var hasAPIKey = false
    var errorMessage: String?

    /// 기록을 복사할 폴더 이름. 고르지 않았으면 nil.
    private(set) var exportFolderName: String?
    /// 마지막 복사가 실패한 이유
    private(set) var exportFailure: String?
    /// 방금 복사한 결과 안내
    private(set) var exportNotice: String?
    var exportsTranscripts: Bool {
        didSet {
            settings.exportsTranscripts = exportsTranscripts
            // 끄면 이미 복사한 원문을 바로 지워야 하므로, 폴더가 있으면 곧바로 다시 맞춘다.
            guard exportFolderName != nil else { return }
            exportNow()
        }
    }

    init(
        settings: AppSettings,
        apiKeys: APIKeyStoring,
        folders: ExportFolderStoring,
        exportKnowledge: ExportKnowledgeUseCase
    ) {
        self.settings = settings
        self.apiKeys = apiKeys
        self.folders = folders
        self.exportKnowledge = exportKnowledge
        self.transcriptionModel = settings.transcriptionModel
        self.exportsTranscripts = settings.exportsTranscripts
        self.sharesTextWithClaude = settings.sharesTextWithClaude
        refreshKeyState()
        refreshExportState()
    }

    /// 폴더 선택기의 결과를 받는다. 고르면 바로 한 번 복사한다.
    func chooseFolder(_ result: Result<URL, Error>) {
        do {
            try folders.select(try result.get())
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        exportNow()
    }

    func clearFolder() {
        folders.clear()
        exportNotice = nil
        refreshExportState()
    }

    func exportNow() {
        do {
            let report = try exportKnowledge.execute()
            exportNotice = Self.notice(for: report)
        } catch {
            exportNotice = nil
        }
        refreshExportState()
    }

    private func refreshExportState() {
        exportFolderName = folders.folderName
        exportFailure = folders.lastFailure
    }

    private static func notice(for report: ExportReport) -> String {
        if report.transcripts > 0 {
            return "하루 정리 \(report.digests)개와 받아쓰기 \(report.transcripts)개를 복사했어요."
        }
        return "하루 정리 \(report.digests)개를 복사했어요."
    }

    /// 개인정보 처리방침(Notion). App Store Connect에 적는 주소와 같아야 한다.
    /// Notion에서 웹에 게시한 뒤 공개 주소가 다르면 여기를 바꾼다.
    static let privacyPolicyURL = URL(string: "https://www.notion.so/4456be7b8f5f81a59b00d7d46efa6a78")!

    /// 키를 발급받는 페이지
    static let keyConsoleURL = URL(string: "https://console.anthropic.com/settings/keys")!

    private var trimmedInput: String {
        apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var canSaveKey: Bool {
        !trimmedInput.isEmpty
    }

    /// Anthropic API 키는 보통 `sk-ant-`로 시작한다. 다르면 안내만 하고 막지는 않는다.
    var showsKeyFormatHint: Bool {
        canSaveKey && !trimmedInput.hasPrefix("sk-ant-")
    }

    /// 입력한 키를 가려서 보여준다. 붙여넣은 키가 맞는지 확인하는 용도. 예: "sk-ant-…a1b2"
    var maskedKeyInput: String? {
        let key = trimmedInput
        guard !key.isEmpty else { return nil }
        guard key.count > 12 else { return String(repeating: "•", count: key.count) }
        return "\(key.prefix(7))…\(key.suffix(4))"
    }

    /// 붙여넣기 버튼으로 받은 글을 입력칸에 넣는다.
    func pasteKey(_ text: String) {
        apiKeyInput = text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func saveKey() {
        let key = apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        do {
            try apiKeys.save(key)
            apiKeyInput = ""
        } catch {
            errorMessage = error.localizedDescription
        }
        refreshKeyState()
    }

    func removeKey() {
        do {
            try apiKeys.delete()
        } catch {
            errorMessage = error.localizedDescription
        }
        refreshKeyState()
    }

    private func refreshKeyState() {
        do {
            hasAPIKey = try apiKeys.load() != nil
        } catch {
            hasAPIKey = false
            errorMessage = error.localizedDescription
        }
    }
}
