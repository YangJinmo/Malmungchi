import Foundation

/// 고른 폴더에 기록을 복사한다. 폴더를 고르기 전에는 아무것도 복사하지 않는다.
struct ExportKnowledgeUseCase {
    let folders: ExportFolderStoring
    let exporter: KnowledgeExporting
    let settings: AppSettings

    @discardableResult
    func execute() throws -> ExportReport {
        do {
            let includeTranscripts = settings.exportsTranscripts
            let report = try folders.withFolder { folder in
                try exporter.export(to: folder, includeTranscripts: includeTranscripts)
            }
            folders.lastFailure = nil
            return report
        } catch {
            if (error as? ExportError) != .folderNotChosen {
                folders.lastFailure = error.localizedDescription
            }
            throw error
        }
    }

    /// 정리가 바뀔 때 자동으로 부른다. 폴더가 없으면 건너뛰고, 실패해도 던지지 않는다(이유는 남긴다).
    func executeIfConfigured() {
        guard folders.folderName != nil else { return }
        _ = try? execute()
    }
}
