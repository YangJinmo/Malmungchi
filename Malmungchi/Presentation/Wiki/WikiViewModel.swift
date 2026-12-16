import Foundation
import Observation

@MainActor
@Observable
final class WikiViewModel {
    private(set) var people: [WikiNote] = []
    private(set) var projects: [WikiNote] = []
    private(set) var errorMessage: String?

    private let wiki: WikiRepository
    private let recordings: RecordingRepository

    init(wiki: WikiRepository, recordings: RecordingRepository) {
        self.wiki = wiki
        self.recordings = recordings
    }

    func load() {
        do {
            let notes = try wiki.notes()
            people = notes.filter { $0.kind == .person }.sorted { $0.updatedAt > $1.updatedAt }
            projects = notes.filter { $0.kind == .project }.sorted { $0.updatedAt > $1.updatedAt }
            errorMessage = nil
        } catch {
            errorMessage = "위키를 읽지 못했어요. \(error.localizedDescription)"
        }
    }

    /// 쪽지를 지우고, 같은 이름이 다음 정리에서 다시 생기지 않게 무시 목록에 올린다.
    func delete(_ note: WikiNote) {
        do {
            try wiki.delete(note)
            try wiki.addIgnoredKey(WikiNaming.key(for: note.name))
            errorMessage = nil
        } catch {
            errorMessage = "쪽지를 지우지 못했어요. \(error.localizedDescription)"
        }
        load()
    }

    /// 사실이 나온 녹음. 녹음이 지워졌으면 nil.
    func sourceHit(for fact: WikiFact) -> SearchHit? {
        guard let recording = try? recordings.recording(id: fact.source.recordingID) else { return nil }
        return SearchHit(recording: recording, startTime: fact.source.time)
    }
}
