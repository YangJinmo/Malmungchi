import Foundation

/// 앱 설정. API 키처럼 비밀인 값은 여기에 두지 않는다 (`APIKeyStoring`).
protocol AppSettings: AnyObject {
    var transcriptionModel: TranscriptionModel { get set }
    /// 고른 폴더에 받아쓰기 원문도 복사할지. 기본은 끔.
    var exportsTranscripts: Bool { get set }
    /// 받아쓴 글을 Claude(Anthropic)로 보내는 데 동의했는지. 기본은 끔.
    /// 끄면 다음에 하루 정리나 질문하기를 할 때 다시 묻는다.
    var sharesTextWithClaude: Bool { get set }
}
