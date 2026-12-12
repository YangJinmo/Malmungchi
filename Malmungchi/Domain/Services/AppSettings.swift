import Foundation

/// 앱 설정. API 키처럼 비밀인 값은 여기에 두지 않는다 (`APIKeyStoring`).
protocol AppSettings: AnyObject {
    var transcriptionModel: TranscriptionModel { get set }
    /// 고른 폴더에 받아쓰기 원문도 복사할지. 기본은 끔.
    var exportsTranscripts: Bool { get set }
}
