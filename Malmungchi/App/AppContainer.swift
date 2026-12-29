import Foundation

/// 의존성 조립 지점 (Composition Root). 여기서만 구체 타입을 안다.
final class AppContainer {
    let recordings: RecordingRepository
    let transcripts: TranscriptRepository
    let storage: AudioStorage
    let recorder: AudioRecording
    let transcriber: Transcribing
    let settings: AppSettings
    let apiKeys: APIKeyStoring
    let digests: DigestRepository
    let digestGenerator: DailyDigestGenerating
    let wiki: WikiRepository
    let questionAnswerer: QuestionAnswering
    let reminders: ReminderAdding
    let exportFolders: ExportFolderStoring
    let knowledgeExporter: KnowledgeExporting
    /// 앱 그룹 권한이 없으면(서명 없는 빌드) nil. 공유 시트 가져오기는 건너뛴다.
    let sharedInbox: SharedAudioInbox?

    init(
        recordings: RecordingRepository,
        transcripts: TranscriptRepository,
        storage: AudioStorage,
        recorder: AudioRecording,
        transcriber: Transcribing,
        settings: AppSettings,
        apiKeys: APIKeyStoring,
        digests: DigestRepository,
        digestGenerator: DailyDigestGenerating,
        wiki: WikiRepository,
        questionAnswerer: QuestionAnswering,
        reminders: ReminderAdding,
        exportFolders: ExportFolderStoring,
        knowledgeExporter: KnowledgeExporting,
        sharedInbox: SharedAudioInbox? = nil
    ) {
        self.recordings = recordings
        self.transcripts = transcripts
        self.storage = storage
        self.recorder = recorder
        self.transcriber = transcriber
        self.settings = settings
        self.apiKeys = apiKeys
        self.digests = digests
        self.digestGenerator = digestGenerator
        self.wiki = wiki
        self.questionAnswerer = questionAnswerer
        self.reminders = reminders
        self.exportFolders = exportFolders
        self.knowledgeExporter = knowledgeExporter
        self.sharedInbox = sharedInbox
    }

    /// Documents/Malmungchi 아래에 Audio, Transcripts, recordings.json을 둔다.
    /// 파일 앱에서 보이므로 나중에 옵시디언 볼트로 그대로 열 수 있다.
    static func live(fileManager: FileManager = .default) throws -> AppContainer {
        let documents = try fileManager.url(
            for: .documentDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let settings = UserDefaultsAppSettings()
        let apiKeys = KeychainAPIKeyStore()
        let root = documents.appendingPathComponent("Malmungchi", isDirectory: true)
        let digestsDirectory = root.appendingPathComponent("Digests", isDirectory: true)
        let transcriptsDirectory = root.appendingPathComponent("Transcripts", isDirectory: true)

        return AppContainer(
            recordings: JSONRecordingRepository(fileURL: root.appendingPathComponent("recordings.json")),
            transcripts: try FileTranscriptRepository(directory: transcriptsDirectory),
            storage: try FileAudioStorage(directory: root.appendingPathComponent("Audio", isDirectory: true)),
            recorder: AVAudioRecorderService(),
            transcriber: WhisperKitTranscriber(modelProvider: { settings.transcriptionModel }),
            settings: settings,
            apiKeys: apiKeys,
            digests: try FileDigestRepository(directory: digestsDirectory),
            digestGenerator: ClaudeDigestGenerator(apiKeys: apiKeys),
            wiki: try FileWikiRepository(directory: root.appendingPathComponent("Wiki", isDirectory: true)),
            questionAnswerer: ClaudeQuestionAnswerer(apiKeys: apiKeys),
            reminders: EventKitReminderService(),
            exportFolders: BookmarkExportFolderStore(),
            knowledgeExporter: FileKnowledgeExporter(
                digestsDirectory: digestsDirectory,
                transcriptsDirectory: transcriptsDirectory,
                wikiDirectory: root.appendingPathComponent("Wiki", isDirectory: true)
            ),
            sharedInbox: SharedInbox.directoryURL().map { FileSharedAudioInbox(root: $0) }
        )
    }

    private var transcribeUseCase: TranscribeRecordingUseCase {
        TranscribeRecordingUseCase(
            recordings: recordings,
            transcripts: transcripts,
            storage: storage,
            transcriber: transcriber
        )
    }

    @MainActor
    func makeListViewModel() -> RecordingListViewModel {
        let importAudio = ImportAudioUseCase(storage: storage, repository: recordings)
        return RecordingListViewModel(
            fetchRecordings: FetchRecordingsUseCase(repository: recordings),
            recordAudio: RecordAudioUseCase(recorder: recorder, storage: storage, repository: recordings),
            importAudio: importAudio,
            transcribeRecording: transcribeUseCase,
            deleteRecording: DeleteRecordingUseCase(recordings: recordings, transcripts: transcripts, storage: storage),
            importSharedAudio: sharedInbox.map { ImportSharedAudioUseCase(inbox: $0, importAudio: importAudio) }
        )
    }

    private var exportKnowledge: ExportKnowledgeUseCase {
        ExportKnowledgeUseCase(folders: exportFolders, exporter: knowledgeExporter, settings: settings)
    }

    @MainActor
    func makeDigestViewModel(for date: Date) -> DailyDigestViewModel {
        DailyDigestViewModel(
            date: date,
            fetchDigest: FetchDailyDigestUseCase(digests: digests),
            generateDigest: GenerateDailyDigestUseCase(
                recordings: recordings,
                transcripts: transcripts,
                digests: digests,
                generator: digestGenerator,
                wiki: UpdateWikiUseCase(wiki: wiki)
            ),
            addTodos: AddTodosToRemindersUseCase(reminders: reminders, digests: digests),
            exportKnowledge: exportKnowledge,
            markEventAdded: MarkEventAddedToCalendarUseCase(digests: digests),
            copier: PasteboardTextCopier()
        )
    }

    @MainActor
    func makeSearchViewModel() -> SearchViewModel {
        SearchViewModel(searchRecordings: SearchRecordingsUseCase(recordings: recordings, transcripts: transcripts))
    }

    @MainActor
    func makeAskViewModel() -> AskViewModel {
        AskViewModel(askRecords: AskRecordsUseCase(
            recordings: recordings,
            transcripts: transcripts,
            answerer: questionAnswerer
        ))
    }

    @MainActor
    func makeWikiViewModel() -> WikiViewModel {
        WikiViewModel(wiki: wiki, recordings: recordings)
    }

    @MainActor
    func makeSettingsViewModel() -> SettingsViewModel {
        SettingsViewModel(settings: settings, apiKeys: apiKeys, folders: exportFolders, exportKnowledge: exportKnowledge)
    }

    @MainActor
    func makeDetailViewModel(for recording: Recording, startTime: TimeInterval? = nil) -> RecordingDetailViewModel {
        RecordingDetailViewModel(
            recording: recording,
            recordings: recordings,
            fetchTranscript: FetchTranscriptUseCase(transcripts: transcripts),
            transcribeRecording: transcribeUseCase,
            storage: storage,
            player: AVAudioPlayerService(),
            startTime: startTime,
            setSituation: SetRecordingSituationUseCase(recordings: recordings)
        )
    }
}
