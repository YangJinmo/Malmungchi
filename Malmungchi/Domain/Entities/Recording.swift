import Foundation

/// 녹음이 어디서 들어왔는지.
enum RecordingSource: String, Codable, Hashable, Sendable {
    /// 앱 안에서 직접 녹음
    case inApp
    /// 통화 녹음·음성 메모 등 외부 파일을 가져옴
    case imported
}

/// 받아쓰기 진행 상태.
enum TranscriptionStatus: Codable, Hashable, Sendable {
    case pending
    case inProgress
    case completed
    case failed(message: String)
}

/// 하나의 오디오 기록. 오디오 파일 자체는 `AudioStorage`가, 메타데이터는 `RecordingRepository`가 관리한다.
struct Recording: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    let createdAt: Date
    let fileName: String
    var title: String
    let duration: TimeInterval
    let source: RecordingSource
    var status: TranscriptionStatus
    /// 어떤 상황의 녹음인지. 모르면 nil.
    var situation: Situation?
    /// 사용자가 직접 고른 상황이면 true. 이때는 하루 정리가 상황을 바꾸지 않는다.
    var situationSetByUser: Bool

    init(
        id: UUID = UUID(),
        createdAt: Date,
        fileName: String,
        title: String,
        duration: TimeInterval,
        source: RecordingSource,
        status: TranscriptionStatus = .pending,
        situation: Situation? = nil,
        situationSetByUser: Bool = false
    ) {
        self.id = id
        self.createdAt = createdAt
        self.fileName = fileName
        self.title = title
        self.duration = duration
        self.source = source
        self.status = status
        self.situation = situation
        self.situationSetByUser = situationSetByUser
    }
}

extension Recording {
    /// `situation`이 없는 예전 recordings.json도 읽는다. 모르는 상황 값은 nil로 읽는다.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        fileName = try container.decode(String.self, forKey: .fileName)
        title = try container.decode(String.self, forKey: .title)
        duration = try container.decode(TimeInterval.self, forKey: .duration)
        source = try container.decode(RecordingSource.self, forKey: .source)
        status = try container.decode(TranscriptionStatus.self, forKey: .status)
        situation = (try? container.decodeIfPresent(Situation.self, forKey: .situation)) ?? nil
        situationSetByUser = try container.decodeIfPresent(Bool.self, forKey: .situationSetByUser) ?? false
    }
}
