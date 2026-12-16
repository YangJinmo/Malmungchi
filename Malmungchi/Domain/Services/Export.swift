import Foundation

/// 복사한 파일 개수
struct ExportReport: Equatable {
    var digests: Int
    var transcripts: Int
    /// 사람·프로젝트 위키 노트
    var notes: Int = 0
}

enum ExportError: Error, LocalizedError, Equatable {
    case folderNotChosen
    /// 폴더가 지워졌거나 접근 권한을 잃었다.
    case folderUnavailable

    var errorDescription: String? {
        switch self {
        case .folderNotChosen:
            "복사할 폴더를 아직 고르지 않았어요."
        case .folderUnavailable:
            "고른 폴더를 열 수 없어요. 폴더가 지워졌거나 접근 권한이 없어졌을 수 있어요. 폴더를 다시 골라 주세요."
        }
    }
}

/// 사용자가 고른 복사 폴더를 기억한다. 사용자가 고르기 전에는 비어 있다.
protocol ExportFolderStoring: AnyObject {
    /// 화면에 보여줄 폴더 이름. 고르지 않았으면 nil.
    var folderName: String? { get }
    /// 마지막 복사가 실패한 이유. 성공하면 nil.
    var lastFailure: String? { get set }
    func select(_ url: URL) throws
    func clear()
    /// 폴더를 열어 `body`를 실행하고 닫는다. 고르지 않았으면 `folderNotChosen`, 열 수 없으면 `folderUnavailable`.
    func withFolder<T>(_ body: (URL) throws -> T) throws -> T
}

/// 하루 정리(와 원하면 받아쓰기 원문)를 폴더에 복사한다. 오디오는 복사하지 않는다.
protocol KnowledgeExporting: AnyObject {
    func export(to folder: URL, includeTranscripts: Bool) throws -> ExportReport
}
