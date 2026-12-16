import Foundation
import Testing
@testable import Malmungchi

@Suite("ExportKnowledgeUseCase")
struct ExportKnowledgeUseCaseTests {
    private func makeSUT(
        folderName: String? = "기록",
        exportsTranscripts: Bool = false
    ) -> (useCase: ExportKnowledgeUseCase, folders: FakeExportFolders, exporter: FakeKnowledgeExporter) {
        let folders = FakeExportFolders(folderName: folderName)
        let exporter = FakeKnowledgeExporter()
        let settings = InMemoryAppSettings(exportsTranscripts: exportsTranscripts)
        return (ExportKnowledgeUseCase(folders: folders, exporter: exporter, settings: settings), folders, exporter)
    }

    @Test("폴더를 고르지 않았으면 복사하지 않고 알려 준다")
    func requiresFolder() {
        let sut = makeSUT(folderName: nil)
        #expect(throws: ExportError.folderNotChosen) { try sut.useCase.execute() }
        #expect(sut.exporter.calls.isEmpty)
    }

    @Test("받아쓰기 원문은 설정을 켰을 때만 복사하도록 넘긴다")
    func passesTranscriptSetting() throws {
        let off = makeSUT(exportsTranscripts: false)
        try off.useCase.execute()
        #expect(off.exporter.calls.map(\.includeTranscripts) == [false])

        let on = makeSUT(exportsTranscripts: true)
        try on.useCase.execute()
        #expect(on.exporter.calls.map(\.includeTranscripts) == [true])
        #expect(on.exporter.calls.first?.folder == on.folders.url)
    }

    @Test("실패하면 이유를 남기고 에러를 던지고, 다음에 성공하면 이유를 지운다")
    func recordsAndClearsFailure() throws {
        let sut = makeSUT()
        sut.exporter.failure = StubError()
        #expect(throws: StubError.self) { try sut.useCase.execute() }
        #expect(sut.folders.lastFailure == "stub failure")

        sut.exporter.failure = nil
        try sut.useCase.execute()
        #expect(sut.folders.lastFailure == nil)
    }

    @Test("자동 복사는 폴더가 없으면 아무것도 하지 않는다")
    func quietSkipsWithoutFolder() {
        let sut = makeSUT(folderName: nil)
        sut.useCase.executeIfConfigured()
        #expect(sut.exporter.calls.isEmpty)
        #expect(sut.folders.lastFailure == nil)
    }

    @Test("자동 복사는 실패해도 던지지 않고 이유만 남긴다")
    func quietSwallowsFailure() {
        let sut = makeSUT()
        sut.exporter.failure = StubError()
        sut.useCase.executeIfConfigured()
        #expect(sut.folders.lastFailure == "stub failure")
    }
}

@Suite("FileKnowledgeExporter")
struct FileKnowledgeExporterTests {
    private let digestName = "2026-11-04.md"
    private let transcriptID = UUID().uuidString

    private struct Layout {
        let root: URL
        var digests: URL { root.appendingPathComponent("src/Digests") }
        var transcripts: URL { root.appendingPathComponent("src/Transcripts") }
        var wiki: URL { root.appendingPathComponent("src/Wiki") }
        var destination: URL { root.appendingPathComponent("dest") }
    }

    private func makeLayout() throws -> Layout {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("export-\(UUID().uuidString)")
        let layout = Layout(root: root)
        for url in [layout.digests, layout.transcripts, layout.destination] {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return layout
    }

    private func write(_ text: String, to url: URL) throws {
        try Data(text.utf8).write(to: url)
    }

    private func read(_ url: URL) -> String? {
        try? String(contentsOf: url, encoding: .utf8)
    }

    private func exporter(_ layout: Layout) -> FileKnowledgeExporter {
        FileKnowledgeExporter(
            digestsDirectory: layout.digests, transcriptsDirectory: layout.transcripts, wikiDirectory: layout.wiki
        )
    }

    @Test("하루 정리 마크다운만 Digests에 복사하고 앱용 json은 복사하지 않는다")
    func copiesDigestMarkdownOnly() throws {
        let layout = try makeLayout()
        try write("정리", to: layout.digests.appendingPathComponent(digestName))
        try write("{}", to: layout.digests.appendingPathComponent("2026-11-04.json"))

        let report = try exporter(layout).export(to: layout.destination, includeTranscripts: false)

        #expect(report == ExportReport(digests: 1, transcripts: 0))
        #expect(read(layout.destination.appendingPathComponent("Digests/\(digestName)")) == "정리")
        #expect(!FileManager.default.fileExists(atPath: layout.destination.appendingPathComponent("Digests/2026-11-04.json").path))
    }

    @Test("위키 노트는 People·Projects의 마크다운만 복사하고 앱용 json·ignored는 복사하지 않는다")
    func copiesWikiMarkdownOnly() throws {
        let layout = try makeLayout()
        for (folder, name) in [("People", "김대리"), ("Projects", "리뉴얼")] {
            let dir = layout.wiki.appendingPathComponent(folder)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try write("노트 \(name)", to: dir.appendingPathComponent("\(name).md"))
            try write("{}", to: dir.appendingPathComponent("\(name).json"))
        }
        try write("[]", to: layout.wiki.appendingPathComponent("ignored.json"))

        let report = try exporter(layout).export(to: layout.destination, includeTranscripts: false)

        #expect(report.notes == 2)
        #expect(read(layout.destination.appendingPathComponent("Wiki/People/김대리.md")) == "노트 김대리")
        #expect(read(layout.destination.appendingPathComponent("Wiki/Projects/리뉴얼.md")) == "노트 리뉴얼")
        #expect(!FileManager.default.fileExists(atPath: layout.destination.appendingPathComponent("Wiki/People/김대리.json").path))
        #expect(!FileManager.default.fileExists(atPath: layout.destination.appendingPathComponent("Wiki/ignored.json").path))
    }

    @Test("지운 위키 노트는 복사본에서도 지운다")
    func removesDeletedWikiNotes() throws {
        let layout = try makeLayout()
        let people = layout.wiki.appendingPathComponent("People")
        try FileManager.default.createDirectory(at: people, withIntermediateDirectories: true)
        try write("a", to: people.appendingPathComponent("김대리.md"))
        _ = try exporter(layout).export(to: layout.destination, includeTranscripts: false)

        try FileManager.default.removeItem(at: people.appendingPathComponent("김대리.md"))
        let report = try exporter(layout).export(to: layout.destination, includeTranscripts: false)

        #expect(report.notes == 0)
        #expect(!FileManager.default.fileExists(atPath: layout.destination.appendingPathComponent("Wiki/People/김대리.md").path))
    }

    @Test("받아쓰기 원문은 켜지 않으면 복사하지 않는다")
    func transcriptsStayOffByDefault() throws {
        let layout = try makeLayout()
        try write("원문", to: layout.transcripts.appendingPathComponent("\(transcriptID).md"))

        _ = try exporter(layout).export(to: layout.destination, includeTranscripts: false)

        #expect(!FileManager.default.fileExists(atPath: layout.destination.appendingPathComponent("Transcripts").path))
    }

    @Test("받아쓰기 원문을 켜면 Transcripts에 복사한다")
    func copiesTranscriptsWhenOn() throws {
        let layout = try makeLayout()
        try write("원문", to: layout.transcripts.appendingPathComponent("\(transcriptID).md"))
        try write("{}", to: layout.transcripts.appendingPathComponent("\(transcriptID).json"))

        let report = try exporter(layout).export(to: layout.destination, includeTranscripts: true)

        #expect(report.transcripts == 1)
        #expect(read(layout.destination.appendingPathComponent("Transcripts/\(transcriptID).md")) == "원문")
        #expect(!FileManager.default.fileExists(atPath: layout.destination.appendingPathComponent("Transcripts/\(transcriptID).json").path))
    }

    @Test("원문 복사를 끄면 이미 복사한 원문을 지우고 내가 둔 다른 파일은 건드리지 않는다")
    func turningTranscriptsOffRemovesCopies() throws {
        let layout = try makeLayout()
        try write("원문", to: layout.transcripts.appendingPathComponent("\(transcriptID).md"))
        let sut = exporter(layout)
        _ = try sut.export(to: layout.destination, includeTranscripts: true)
        let mine = layout.destination.appendingPathComponent("Transcripts/내 메모.md")
        try write("내 글", to: mine)

        _ = try sut.export(to: layout.destination, includeTranscripts: false)

        #expect(!FileManager.default.fileExists(atPath: layout.destination.appendingPathComponent("Transcripts/\(transcriptID).md").path))
        #expect(read(mine) == "내 글")
    }

    @Test("앱에서 사라진 파일은 복사본에서도 지우고 내용이 바뀌면 덮어쓴다")
    func mirrorsChangesAndRemovals() throws {
        let layout = try makeLayout()
        let source = layout.digests.appendingPathComponent(digestName)
        let other = layout.digests.appendingPathComponent("2026-11-05.md")
        try write("첫 번째", to: source)
        try write("다음 날", to: other)
        let sut = exporter(layout)
        _ = try sut.export(to: layout.destination, includeTranscripts: false)

        try write("고친 내용", to: source)
        try FileManager.default.removeItem(at: other)
        let report = try sut.export(to: layout.destination, includeTranscripts: false)

        #expect(report.digests == 1)
        #expect(read(layout.destination.appendingPathComponent("Digests/\(digestName)")) == "고친 내용")
        #expect(!FileManager.default.fileExists(atPath: layout.destination.appendingPathComponent("Digests/2026-11-05.md").path))
    }

    @Test("고른 폴더 바로 아래의 다른 파일과 폴더는 건드리지 않는다")
    func leavesOtherFilesAlone() throws {
        let layout = try makeLayout()
        let note = layout.destination.appendingPathComponent("옵시디언 메모.md")
        try write("그대로", to: note)

        _ = try exporter(layout).export(to: layout.destination, includeTranscripts: true)

        #expect(read(note) == "그대로")
    }

    @Test("복사할 파일이 하나도 없어도 에러가 아니다")
    func emptySourcesAreFine() throws {
        let layout = try makeLayout()
        let report = try exporter(layout).export(to: layout.destination, includeTranscripts: true)
        #expect(report == ExportReport(digests: 0, transcripts: 0))
    }
}

@Suite("BookmarkExportFolderStore")
struct BookmarkExportFolderStoreTests {
    private func makeDefaults() -> UserDefaults {
        let name = "BookmarkExportFolderStoreTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func makeFolder(named name: String = "기록") throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test("고르기 전에는 폴더가 없고 열려고 하면 알려 준다")
    func startsEmpty() {
        let store = BookmarkExportFolderStore(defaults: makeDefaults())
        #expect(store.folderName == nil)
        #expect(throws: ExportError.folderNotChosen) { try store.withFolder { _ in 0 } }
    }

    @Test("고른 폴더를 기억하고 앱을 다시 켜도 같은 폴더를 연다")
    func remembersFolder() throws {
        let defaults = makeDefaults()
        let folder = try makeFolder()

        try BookmarkExportFolderStore(defaults: defaults).select(folder)

        let reopened = BookmarkExportFolderStore(defaults: defaults)
        #expect(reopened.folderName == "기록")
        let opened = try reopened.withFolder { $0 }
        #expect(opened.resolvingSymlinksInPath().path == folder.resolvingSymlinksInPath().path)
    }

    @Test("폴더가 지워졌으면 조용히 넘어가지 않고 알려 준다")
    func deletedFolderIsReported() throws {
        let store = BookmarkExportFolderStore(defaults: makeDefaults())
        let folder = try makeFolder()
        try store.select(folder)
        try FileManager.default.removeItem(at: folder)

        #expect(throws: ExportError.folderUnavailable) { try store.withFolder { _ in 0 } }
    }

    @Test("폴더 선택을 지우면 처음 상태로 돌아간다")
    func clearForgetsFolder() throws {
        let store = BookmarkExportFolderStore(defaults: makeDefaults())
        try store.select(try makeFolder())
        store.lastFailure = "문제"

        store.clear()

        #expect(store.folderName == nil)
        #expect(store.lastFailure == nil)
        #expect(throws: ExportError.folderNotChosen) { try store.withFolder { _ in 0 } }
    }

    @Test("복사 실패 이유를 저장하고 다시 읽는다")
    func persistsFailure() {
        let defaults = makeDefaults()
        BookmarkExportFolderStore(defaults: defaults).lastFailure = "문제"
        #expect(BookmarkExportFolderStore(defaults: defaults).lastFailure == "문제")
    }
}

@MainActor
@Suite("Settings export")
struct SettingsExportTests {
    private func makeSUT(folderName: String? = nil) -> (
        viewModel: SettingsViewModel, folders: FakeExportFolders, exporter: FakeKnowledgeExporter, settings: InMemoryAppSettings
    ) {
        let settings = InMemoryAppSettings()
        let folders = FakeExportFolders(folderName: folderName)
        let exporter = FakeKnowledgeExporter()
        let viewModel = SettingsViewModel(
            settings: settings,
            apiKeys: InMemoryAPIKeyStore(),
            folders: folders,
            exportKnowledge: ExportKnowledgeUseCase(folders: folders, exporter: exporter, settings: settings)
        )
        return (viewModel, folders, exporter, settings)
    }

    @Test("폴더를 고르면 이름을 보여주고 바로 한 번 복사한다")
    func choosingFolderCopiesOnce() {
        let sut = makeSUT()
        #expect(sut.viewModel.exportFolderName == nil)

        sut.viewModel.chooseFolder(.success(URL(fileURLWithPath: "/Users/me/내 기록")))

        #expect(sut.viewModel.exportFolderName == "내 기록")
        #expect(sut.exporter.calls.count == 1)
        #expect(sut.viewModel.exportNotice == "하루 정리 1개를 복사했어요.")
    }

    @Test("폴더 선택이 취소되거나 실패하면 에러만 보여주고 복사하지 않는다")
    func chooseFailure() {
        let sut = makeSUT()
        sut.viewModel.chooseFolder(.failure(StubError()))
        #expect(sut.viewModel.errorMessage == "stub failure")
        #expect(sut.exporter.calls.isEmpty)
        #expect(sut.viewModel.exportFolderName == nil)
    }

    @Test("복사에 실패하면 실패 이유를 설정 화면에 보여준다")
    func showsFailure() {
        let sut = makeSUT(folderName: "기록")
        sut.exporter.failure = StubError()

        sut.viewModel.exportNow()

        #expect(sut.viewModel.exportFailure == "stub failure")
    }

    @Test("원문 복사 스위치는 설정에 저장하고 폴더가 있으면 바로 반영한다")
    func togglingTranscriptsReExports() {
        let sut = makeSUT(folderName: "기록")

        sut.viewModel.exportsTranscripts = true

        #expect(sut.settings.exportsTranscripts)
        #expect(sut.exporter.calls.map(\.includeTranscripts) == [true])

        sut.viewModel.exportsTranscripts = false
        #expect(sut.exporter.calls.map(\.includeTranscripts) == [true, false])
    }

    @Test("폴더가 없을 때 스위치를 바꿔도 아무것도 복사하지 않는다")
    func togglingWithoutFolderDoesNothing() {
        let sut = makeSUT()
        sut.viewModel.exportsTranscripts = true
        #expect(sut.exporter.calls.isEmpty)
    }

    @Test("폴더 선택을 지우면 이름이 사라진다")
    func clearFolder() {
        let sut = makeSUT(folderName: "기록")
        sut.viewModel.clearFolder()
        #expect(sut.viewModel.exportFolderName == nil)
    }
}
