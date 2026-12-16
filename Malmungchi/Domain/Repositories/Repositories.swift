import Foundation

/// 녹음 메타데이터 저장소.
protocol RecordingRepository: AnyObject {
    /// 최신순으로 정렬된 전체 녹음.
    func fetchAll() throws -> [Recording]
    func recording(id: UUID) throws -> Recording?
    /// 같은 id가 있으면 덮어쓴다.
    func save(_ recording: Recording) throws
    func delete(id: UUID) throws
}

/// 받아쓰기 결과 저장소.
protocol TranscriptRepository: AnyObject {
    func transcript(for recordingID: UUID) throws -> Transcript?
    /// 메타데이터(제목, 날짜)는 마크다운 내보내기에 쓰인다.
    func save(_ transcript: Transcript, for recording: Recording) throws
    func delete(for recordingID: UUID) throws
}

/// 오디오 파일 저장소.
protocol AudioStorage: AnyObject {
    func makeRecordingFileName() -> String
    func url(for fileName: String) -> URL
    /// 외부 파일을 복사해 오고 저장된 파일 이름을 돌려준다.
    func importFile(from sourceURL: URL) throws -> String
    func duration(of fileName: String) async throws -> TimeInterval
    func remove(fileName: String) throws
}

/// 하루 정리 저장소. 하루에 하나만 둔다.
protocol DigestRepository: AnyObject {
    /// - Parameter date: 그 날의 0시
    func digest(on date: Date) throws -> DailyDigest?
    /// 같은 날의 정리가 있으면 덮어쓴다.
    func save(_ digest: DailyDigest) throws
}

/// 위키 쪽지 저장소.
protocol WikiRepository: AnyObject {
    /// 읽을 수 있는 모든 쪽지.
    func notes() throws -> [WikiNote]
    /// 같은 종류·이름의 쪽지가 있으면 덮어쓴다.
    func save(_ note: WikiNote) throws
    func delete(_ note: WikiNote) throws
    /// 사용자가 지운 이름의 열쇠(`WikiNaming.key`). 이 이름은 쪽지로 다시 만들지 않는다.
    func ignoredKeys() throws -> Set<String>
    func addIgnoredKey(_ key: String) throws
}
