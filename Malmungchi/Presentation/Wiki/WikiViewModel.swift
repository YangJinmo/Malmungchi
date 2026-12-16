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

    /// 이름을 바꾼다. 바꿨으면 true. 못 바꾸면 이유를 `errorMessage`에 둔다.
    @discardableResult
    func rename(_ note: WikiNote, to newName: String) -> Bool {
        edit { try RenameWikiNoteUseCase(wiki: wiki).execute(note, to: newName) }
    }

    /// `note`를 `target`에 합치고 `note`는 지운다. 합쳤으면 true.
    @discardableResult
    func merge(_ note: WikiNote, into target: WikiNote) -> Bool {
        edit { try MergeWikiNotesUseCase(wiki: wiki).execute(note, into: target) }
    }

    /// `note`를 합칠 수 있는 쪽지. 같은 종류의 다른 쪽지다.
    func mergeTargets(for note: WikiNote) -> [WikiNote] {
        (note.kind == .person ? people : projects).filter { $0.name != note.name }
    }

    private func edit(_ work: () throws -> Void) -> Bool {
        var failure: String?
        do {
            try work()
        } catch let error as WikiEditError {
            failure = error.localizedDescription
        } catch {
            failure = "쪽지를 고치지 못했어요. \(error.localizedDescription)"
        }
        load()
        if let failure { errorMessage = failure }
        return failure == nil
    }

    /// 사실이 나온 녹음. 녹음이 지워졌으면 nil.
    func sourceHit(for fact: WikiFact) -> SearchHit? {
        guard let recording = try? recordings.recording(id: fact.source.recordingID) else { return nil }
        return SearchHit(recording: recording, startTime: fact.source.time)
    }
}
