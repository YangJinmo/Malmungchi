import Foundation
import Testing
@testable import Malmungchi

@Suite("상황 분류")
struct SituationTests {
    @Test("상황이 없는 예전 recordings.json도 읽는다")
    func decodesOldRecording() throws {
        let recording = Fixtures.recording(at: Fixtures.date(2026, 11, 4, 9))
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(recording)) as? [String: Any])
        object["situation"] = nil
        object["situationSetByUser"] = nil

        let decoded = try JSONDecoder().decode(Recording.self, from: JSONSerialization.data(withJSONObject: object))

        #expect(decoded.id == recording.id)
        #expect(decoded.situation == nil)
        #expect(decoded.situationSetByUser == false)
    }

    @Test("모르는 상황 값은 nil로 읽고 나머지는 그대로 읽는다")
    func unknownSituationIsNil() throws {
        let recording = Fixtures.recording(at: Fixtures.date(2026, 11, 4, 9))
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(recording)) as? [String: Any])
        object["situation"] = "spaceship"

        let decoded = try JSONDecoder().decode(Recording.self, from: JSONSerialization.data(withJSONObject: object))

        #expect(decoded.situation == nil)
        #expect(decoded.title == recording.title)
    }

    @Test("상황을 저장하고 다시 읽는다")
    func roundTrip() throws {
        var recording = Fixtures.recording(at: Fixtures.date(2026, 11, 4, 9))
        recording.situation = .hospital
        recording.situationSetByUser = true

        let decoded = try JSONDecoder().decode(Recording.self, from: JSONEncoder().encode(recording))

        #expect(decoded == recording)
    }

    @Test("직접 고른 상황은 사용자가 고른 것으로 표시하고, 정하지 않음으로 되돌리면 표시를 지운다")
    func setByUser() throws {
        let recording = Fixtures.recording(at: Fixtures.date(2026, 11, 4, 9))
        let recordings = InMemoryRecordingRepository([recording])
        let useCase = SetRecordingSituationUseCase(recordings: recordings)

        let picked = try useCase.execute(recordingID: recording.id, situation: .hospital)
        #expect(picked.situation == .hospital)
        #expect(picked.situationSetByUser)
        #expect(try recordings.recording(id: recording.id)?.situation == .hospital)

        let cleared = try useCase.execute(recordingID: recording.id, situation: nil)
        #expect(cleared.situation == nil)
        #expect(!cleared.situationSetByUser)
    }

    @Test("없는 녹음의 상황은 바꾸지 않는다")
    func missingRecording() {
        let useCase = SetRecordingSituationUseCase(recordings: InMemoryRecordingRepository())
        #expect(throws: DomainError.recordingNotFound) {
            try useCase.execute(recordingID: UUID(), situation: .call)
        }
    }

    @Test("하루 정리가 제안한 상황을 붙이되, 사용자가 고른 상황은 그대로 둔다")
    func digestAppliesSuggestedSituations() async throws {
        let auto = Fixtures.recording(at: Fixtures.date(2026, 11, 4, 9), status: .completed)
        var chosen = Fixtures.recording(at: Fixtures.date(2026, 11, 4, 14), status: .completed)
        chosen.situation = .meeting
        chosen.situationSetByUser = true

        let recordings = InMemoryRecordingRepository([auto, chosen])
        let transcripts = InMemoryTranscriptRepository()
        for recording in [auto, chosen] {
            try transcripts.save(
                Transcript(recordingID: recording.id, language: "ko", segments: [TranscriptSegment(start: 0, end: 3, text: "내용")], createdAt: recording.createdAt),
                for: recording
            )
        }
        let generator = FakeDigestGenerator(result: .success(DigestContent(
            diary: "병원에 다녀왔다.",
            todos: [],
            decisions: [],
            events: [DigestEvent(title: "재진료", when: "금요일 오후 3시", start: Fixtures.date(2026, 11, 6, 15))],
            situations: [auto.id: .hospital, chosen.id: .call]
        )))
        let digests = InMemoryDigestRepository()
        let useCase = GenerateDailyDigestUseCase(
            recordings: recordings, transcripts: transcripts, digests: digests,
            generator: generator, calendar: Fixtures.seoulCalendar,
            now: { Fixtures.date(2026, 11, 4, 23) }
        )

        let digest = try await useCase.execute(on: Fixtures.date(2026, 11, 4))

        #expect(try recordings.recording(id: auto.id)?.situation == .hospital)
        #expect(try recordings.recording(id: auto.id)?.situationSetByUser == false)
        #expect(try recordings.recording(id: chosen.id)?.situation == .meeting)
        #expect(digest.events.map(\.title) == ["재진료"])
        #expect(try digests.digest(on: Fixtures.date(2026, 11, 4))?.events.count == 1)
    }
}

@Suite("일정과 상황 읽기")
struct DigestEventParsingTests {
    private let first = DigestInput.Entry(number: 1, recordingID: UUID(), startedAt: Fixtures.date(2026, 11, 4, 9), segments: [])
    private let second = DigestInput.Entry(number: 2, recordingID: UUID(), startedAt: Fixtures.date(2026, 11, 4, 15), segments: [])

    private func parse(_ json: String) throws -> DigestContent {
        try DigestParser(timeZone: Fixtures.seoul).parse(Data(json.utf8), entries: [first, second])
    }

    @Test("날짜와 시각이 있으면 그 시각의 일정으로 읽는다")
    func dateAndTime() throws {
        let content = try parse("""
        {"diary": "일기", "events": [{"title": "정형외과 재진료", "when": "금요일 오후 3시", "date": "2026-11-06", "time": "15:00", "recording": 2, "at": 30}]}
        """)

        let event = try #require(content.events.first)
        #expect(event.title == "정형외과 재진료")
        #expect(event.when == "금요일 오후 3시")
        #expect(event.start == Fixtures.date(2026, 11, 6, 15))
        #expect(!event.isAllDay)
        #expect(event.source == DigestSource(recordingID: second.recordingID, time: 30))
    }

    @Test("날짜만 있으면 하루 종일 일정으로 읽는다")
    func dateOnly() throws {
        let content = try parse(#"{"diary": "일기", "events": [{"title": "건강검진", "date": "2026-11-20"}]}"#)
        let event = try #require(content.events.first)
        #expect(event.start == Fixtures.date(2026, 11, 20))
        #expect(event.isAllDay)
    }

    @Test("날짜가 틀리면 시각만 버리고 일정은 남긴다")
    func badDateKeepsEvent() throws {
        let content = try parse(#"{"diary": "일기", "events": [{"title": "미팅", "when": "다음 주쯤", "date": "다음주"}]}"#)
        let event = try #require(content.events.first)
        #expect(event.start == nil)
        #expect(event.when == "다음 주쯤")
    }

    @Test("시각 형식이 틀리면 날짜만 쓴다")
    func badTimeFallsBackToAllDay() throws {
        let content = try parse(#"{"diary": "일기", "events": [{"title": "미팅", "date": "2026-11-06", "time": "오후 세시"}]}"#)
        let event = try #require(content.events.first)
        #expect(event.start == Fixtures.date(2026, 11, 6))
        #expect(event.isAllDay)
    }

    @Test("제목이 빈 일정과 깨진 일정은 버린다")
    func dropsBrokenEvents() throws {
        let content = try parse(#"{"diary": "일기", "events": [{"title": "  "}, {"when": "내일"}, {"title": "약 받기"}]}"#)
        #expect(content.events.map(\.title) == ["약 받기"])
    }

    @Test("상황은 녹음 번호를 녹음 id로 바꾸고, 모르는 값과 번호는 버린다")
    func situations() throws {
        let content = try parse("""
        {"diary": "일기", "situations": [
          {"recording": 1, "situation": "hospital"},
          {"recording": 2, "situation": "spaceship"},
          {"recording": 9, "situation": "call"}
        ]}
        """)
        #expect(content.situations == [first.recordingID: .hospital])
    }

    @Test("일정과 상황이 없어도 예전처럼 읽는다")
    func optional() throws {
        let content = try parse(#"{"diary": "조용한 하루"}"#)
        #expect(content.events.isEmpty)
        #expect(content.situations.isEmpty)
    }

    @Test("일정이 없는 예전 하루 정리 파일도 읽는다")
    func decodesOldDigest() throws {
        let digest = DailyDigest(date: Fixtures.date(2026, 11, 4), diary: "일기", todos: [], decisions: [], generatedAt: Fixtures.date(2026, 11, 4, 22), model: "m")
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(digest)) as? [String: Any])
        object["events"] = nil
        object["calendarEventIDs"] = nil

        let decoded = try JSONDecoder().decode(DailyDigest.self, from: JSONSerialization.data(withJSONObject: object))

        #expect(decoded == digest)
    }

    @Test("요청 형식에 일정과 상황이 있고, 상황은 정해진 값만 고르게 한다")
    func schemaHasEventsAndSituations() throws {
        let body = ClaudeDigestGenerator.body(model: "m", messages: [])
        let config = try #require(body["output_config"] as? [String: Any])
        let format = try #require(config["format"] as? [String: Any])
        let schema = try #require(format["schema"] as? [String: Any])
        let required = try #require(schema["required"] as? [String])
        #expect(required.contains("events"))
        #expect(required.contains("situations"))

        let properties = try #require(schema["properties"] as? [String: Any])
        let eventItems = try #require((properties["events"] as? [String: Any])?["items"] as? [String: Any])
        #expect(eventItems["additionalProperties"] as? Bool == false)
        #expect(eventItems["required"] as? [String] == ["title"])

        let situationItems = try #require((properties["situations"] as? [String: Any])?["items"] as? [String: Any])
        #expect(situationItems["additionalProperties"] as? Bool == false)
        let situationProperties = try #require(situationItems["properties"] as? [String: Any])
        let values = try #require((situationProperties["situation"] as? [String: Any])?["enum"] as? [String])
        #expect(Set(values) == Set(Situation.allCases.map(\.rawValue)))

        let prompt = ClaudeDigestGenerator.systemPrompt
        #expect(prompt.contains("events"))
        #expect(prompt.contains("situations"))
    }
}

@Suite("복사할 글과 캘린더 일정")
struct DigestShareTextTests {
    private let share = DigestShareText(timeZone: Fixtures.seoul)
    private let digest = DailyDigest(
        date: Fixtures.date(2026, 11, 4),
        diary: "일기",
        todos: [DigestTodo(text: "견적서 보내기", due: "금요일"), DigestTodo(text: "우유 사기")],
        decisions: [],
        generatedAt: Fixtures.date(2026, 11, 4, 22),
        model: "m",
        events: [
            DigestEvent(title: "정형외과 재진료", when: "금요일 오후 3시", start: Fixtures.date(2026, 11, 6, 15)),
            DigestEvent(title: "건강검진", start: Fixtures.date(2026, 11, 20), isAllDay: true),
            DigestEvent(title: "팀 회식", when: "다음 달쯤"),
        ]
    )

    @Test("할 일은 기한을 괄호로 붙인다")
    func todoText() {
        #expect(share.text(for: digest.todos[0]) == "견적서 보내기 (금요일)")
        #expect(share.text(for: digest.todos[1]) == "우유 사기")
    }

    @Test("일정은 날짜·시각을 앞에, 날짜를 모르면 말한 때를 뒤에 붙인다")
    func eventText() {
        #expect(share.text(for: digest.events[0]) == "11월 6일 (금) 오후 3:00 정형외과 재진료")
        #expect(share.text(for: digest.events[1]) == "11월 20일 (금) 건강검진")
        #expect(share.text(for: digest.events[2]) == "팀 회식 (다음 달쯤)")
    }

    @Test("모두 복사는 일정 다음에 할 일을 적는다")
    func allText() {
        #expect(share.allText(for: digest) == """
        일정
        - 11월 6일 (금) 오후 3:00 정형외과 재진료
        - 11월 20일 (금) 건강검진
        - 팀 회식 (다음 달쯤)

        할 일
        - 견적서 보내기 (금요일)
        - 우유 사기
        """)
    }

    @Test("할 일도 일정도 없으면 복사할 글이 없다")
    func emptyAllText() {
        let empty = DailyDigest(date: digest.date, diary: "일기", todos: [], decisions: [], generatedAt: digest.generatedAt, model: "m")
        #expect(share.allText(for: empty) == nil)
    }

    @Test("시각이 있는 일정은 한 시간짜리, 날짜만 있는 일정은 하루 종일로 만든다")
    func calendarEvents() throws {
        let timed = try #require(share.calendarEvent(for: digest.events[0], in: digest))
        #expect(timed.title == "정형외과 재진료")
        #expect(timed.start == Fixtures.date(2026, 11, 6, 15))
        #expect(timed.end == Fixtures.date(2026, 11, 6, 16))
        #expect(!timed.isAllDay)
        #expect(timed.notes == "말한 때: 금요일 오후 3시\n말뭉치 2026-11-04 하루 정리")

        let allDay = try #require(share.calendarEvent(for: digest.events[1], in: digest))
        #expect(allDay.isAllDay)
        #expect(allDay.end == Fixtures.date(2026, 11, 21))

        #expect(share.calendarEvent(for: digest.events[2], in: digest) == nil)
    }

    @Test("일정이 있으면 마크다운에 일정 칸과 개수를 넣는다")
    func markdownHasEvents() {
        let markdown = MarkdownDigestFormatter(timeZone: Fixtures.seoul).format(digest)
        #expect(markdown.contains("events: 3"))
        #expect(markdown.contains("## 일정"))
        #expect(markdown.contains("- 11월 6일 (금) 오후 3:00 정형외과 재진료 (금요일 오후 3시)"))
        #expect(markdown.contains("- 팀 회식 (다음 달쯤)"))
    }

    @Test("일정이 없으면 마크다운 모양을 바꾸지 않는다")
    func markdownWithoutEvents() {
        let plain = DailyDigest(date: digest.date, diary: "일기", todos: digest.todos, decisions: [], generatedAt: digest.generatedAt, model: "m")
        let markdown = MarkdownDigestFormatter(timeZone: Fixtures.seoul).format(plain)
        #expect(!markdown.contains("events:"))
        #expect(!markdown.contains("## 일정"))
    }
}

@MainActor
@Suite("하루 정리 화면의 일정·복사")
struct DailyDigestCalendarTests {
    private let day = Fixtures.date(2026, 11, 4)

    private struct SUT {
        let viewModel: DailyDigestViewModel
        let digests: InMemoryDigestRepository
        let copier: FakeTextCopier
        let digest: DailyDigest
    }

    private func makeSUT() throws -> SUT {
        let digests = InMemoryDigestRepository()
        let digest = DailyDigest(
            date: day,
            diary: "일기",
            todos: [DigestTodo(text: "견적서 보내기", due: "금요일")],
            decisions: [],
            generatedAt: Fixtures.date(2026, 11, 4, 22),
            model: "m",
            events: [
                DigestEvent(title: "재진료", when: "금요일 오후 3시", start: Fixtures.date(2026, 11, 6, 15)),
                DigestEvent(title: "회식", when: "다음 달쯤"),
            ]
        )
        try digests.save(digest)
        let copier = FakeTextCopier()
        let recordings = InMemoryRecordingRepository()
        let viewModel = DailyDigestViewModel(
            date: day,
            fetchDigest: FetchDailyDigestUseCase(digests: digests, calendar: Fixtures.seoulCalendar),
            generateDigest: GenerateDailyDigestUseCase(
                recordings: recordings, transcripts: InMemoryTranscriptRepository(), digests: digests,
                generator: FakeDigestGenerator(), calendar: Fixtures.seoulCalendar
            ),
            addTodos: AddTodosToRemindersUseCase(reminders: FakeReminderService(), digests: digests),
            markEventAdded: MarkEventAddedToCalendarUseCase(digests: digests),
            copier: copier,
            shareText: DigestShareText(timeZone: Fixtures.seoul)
        )
        viewModel.load()
        return SUT(viewModel: viewModel, digests: digests, copier: copier, digest: digest)
    }

    @Test("할 일과 일정을 하나씩, 또는 모두 복사하고 안내한다")
    func copies() throws {
        let sut = try makeSUT()

        sut.viewModel.copy(sut.digest.todos[0])
        #expect(sut.copier.copied == ["견적서 보내기 (금요일)"])
        #expect(sut.viewModel.noticeMessage != nil)

        sut.viewModel.copy(sut.digest.events[1])
        #expect(sut.copier.copied.last == "회식 (다음 달쯤)")

        #expect(sut.viewModel.canCopyAll)
        sut.viewModel.copyAll()
        #expect(sut.copier.copied.last?.hasPrefix("일정\n") == true)
    }

    @Test("날짜를 아는 일정만 캘린더 편집 화면을 연다")
    func opensEditorOnlyWithDate() throws {
        let sut = try makeSUT()

        #expect(!sut.viewModel.canAddToCalendar(sut.digest.events[1]))
        sut.viewModel.startAddingToCalendar(sut.digest.events[1])
        #expect(sut.viewModel.pendingCalendarEvent == nil)

        #expect(sut.viewModel.canAddToCalendar(sut.digest.events[0]))
        sut.viewModel.startAddingToCalendar(sut.digest.events[0])
        let pending = try #require(sut.viewModel.pendingCalendarEvent)
        #expect(pending.eventID == sut.digest.events[0].id)
        #expect(pending.draft.start == Fixtures.date(2026, 11, 6, 15))
    }

    @Test("편집 화면에서 저장하면 넣은 일정으로 기록하고, 취소하면 기록하지 않는다")
    func recordsOnlySavedEvents() throws {
        let sut = try makeSUT()
        let event = sut.digest.events[0]

        sut.viewModel.startAddingToCalendar(event)
        sut.viewModel.finishAddingToCalendar(saved: false)
        #expect(sut.viewModel.pendingCalendarEvent == nil)
        #expect(!sut.viewModel.isInCalendar(event))

        sut.viewModel.startAddingToCalendar(event)
        sut.viewModel.finishAddingToCalendar(saved: true)
        #expect(sut.viewModel.isInCalendar(event))
        #expect(try sut.digests.digest(on: day)?.calendarEventIDs == [event.id])
        #expect(sut.viewModel.noticeMessage == "캘린더에 넣었어요.")
    }
}

@MainActor
@Suite("상황 고르기와 거르기 화면")
struct SituationViewModelTests {
    @Test("녹음 화면에서 상황을 고르면 저장한다")
    func detailSetsSituation() throws {
        let recording = Fixtures.recording(at: Fixtures.date(2026, 11, 4, 9))
        let recordings = InMemoryRecordingRepository([recording])
        let transcripts = InMemoryTranscriptRepository()
        let storage = FakeAudioStorage()
        let viewModel = RecordingDetailViewModel(
            recording: recording,
            recordings: recordings,
            fetchTranscript: FetchTranscriptUseCase(transcripts: transcripts),
            transcribeRecording: TranscribeRecordingUseCase(
                recordings: recordings,
                transcripts: transcripts,
                storage: storage,
                transcriber: FakeTranscriber(result: .success(Fixtures.sampleOutput))
            ),
            storage: storage,
            player: FakeAudioPlayer(),
            setSituation: SetRecordingSituationUseCase(recordings: recordings)
        )

        viewModel.setSituation(.hospital)

        #expect(viewModel.recording.situation == .hospital)
        #expect(viewModel.recording.situationSetByUser)
        #expect(try recordings.recording(id: recording.id)?.situation == .hospital)
    }

    @Test("목록에서 상황으로 거르면 그 상황의 녹음만 보여 준다")
    func listFiltersBySituation() {
        var hospital = Fixtures.recording(at: Fixtures.date(2026, 11, 4, 9), title: "병원")
        hospital.situation = .hospital
        let other = Fixtures.recording(at: Fixtures.date(2026, 11, 4, 12), title: "그냥")
        let recordings = InMemoryRecordingRepository([hospital, other])
        let transcripts = InMemoryTranscriptRepository()
        let storage = FakeAudioStorage()
        let viewModel = RecordingListViewModel(
            fetchRecordings: FetchRecordingsUseCase(repository: recordings),
            recordAudio: RecordAudioUseCase(recorder: FakeAudioRecorder(), storage: storage, repository: recordings),
            importAudio: ImportAudioUseCase(storage: storage, repository: recordings),
            transcribeRecording: TranscribeRecordingUseCase(
                recordings: recordings, transcripts: transcripts, storage: storage,
                transcriber: FakeTranscriber(result: .success(Fixtures.sampleOutput))
            ),
            deleteRecording: DeleteRecordingUseCase(recordings: recordings, transcripts: transcripts, storage: storage),
            calendar: Fixtures.seoulCalendar
        )
        viewModel.load()
        #expect(viewModel.days.flatMap(\.recordings).count == 2)

        viewModel.setSituationFilter(.hospital)
        #expect(viewModel.days.flatMap(\.recordings).map(\.title) == ["병원"])

        viewModel.setSituationFilter(.call)
        #expect(viewModel.days.isEmpty)

        viewModel.setSituationFilter(nil)
        #expect(viewModel.days.flatMap(\.recordings).count == 2)
    }
}
