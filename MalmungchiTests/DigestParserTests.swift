import Foundation
import Testing
@testable import Malmungchi

@Suite("DigestParser")
struct DigestParserTests {
    private let first = DigestInput.Entry(number: 1, recordingID: UUID(), startedAt: Fixtures.date(2026, 11, 4, 9), segments: [])
    private let second = DigestInput.Entry(number: 2, recordingID: UUID(), startedAt: Fixtures.date(2026, 11, 4, 15), segments: [])
    private var entries: [DigestInput.Entry] { [first, second] }

    private func parse(_ json: String) throws -> DigestContent {
        try DigestParser().parse(Data(json.utf8), entries: entries)
    }

    @Test("일기, 할 일, 결정 사항을 읽고 출처를 녹음 id로 바꾼다")
    func parsesFullPayload() throws {
        let content = try parse("""
        {
          "diary": "오늘은 통화가 많았다.",
          "todos": [{"text": "견적서 보내기", "due": "금요일", "recording": 2, "at": 75.5}],
          "decisions": [{"text": "디자인은 외주로 하기로 했다", "recording": 1, "at": 12}]
        }
        """)

        #expect(content.diary == "오늘은 통화가 많았다.")
        #expect(content.todos.count == 1)
        #expect(content.todos[0].text == "견적서 보내기")
        #expect(content.todos[0].due == "금요일")
        #expect(content.todos[0].source == DigestSource(recordingID: second.recordingID, time: 75.5))
        #expect(content.decisions[0].source == DigestSource(recordingID: first.recordingID, time: 12))
    }

    @Test("할 일과 결정 사항이 없어도 일기만 있으면 된다")
    func arraysAreOptional() throws {
        let content = try parse(#"{"diary": "조용한 하루"}"#)
        #expect(content.todos.isEmpty)
        #expect(content.decisions.isEmpty)
    }

    @Test("없는 녹음 번호는 출처만 비우고 항목은 남긴다")
    func unknownRecordingNumberDropsSourceOnly() throws {
        let content = try parse(#"{"diary": "a", "todos": [{"text": "전화하기", "recording": 9, "at": 3}]}"#)
        #expect(content.todos.map(\.text) == ["전화하기"])
        #expect(content.todos[0].source == nil)
    }

    @Test("음수 시각은 버리고 녹음만 가리킨다")
    func negativeTimeIsDropped() throws {
        let content = try parse(#"{"diary": "a", "decisions": [{"text": "결정", "recording": 1, "at": -4}]}"#)
        #expect(content.decisions[0].source == DigestSource(recordingID: first.recordingID, time: nil))
    }

    @Test("공백뿐인 항목은 버리고 문장은 다듬는다")
    func trimsAndDropsBlankItems() throws {
        let content = try parse(#"{"diary": "  일기  ", "todos": [{"text": "  "}, {"text": " 사기 ", "due": " "}]}"#)
        #expect(content.diary == "일기")
        #expect(content.todos.map(\.text) == ["사기"])
        #expect(content.todos[0].due == nil)
    }

    @Test("사람과 프로젝트 쪽지 내용을 읽고 사실의 출처를 녹음 id로 바꾼다")
    func parsesEntities() throws {
        let content = try parse("""
        {
          "diary": "a",
          "entities": [
            {"kind": "person", "name": "김 대리", "facts": [{"text": "견적서를 금요일까지 보내기로 했다", "recording": 2, "at": 75}]},
            {"kind": "project", "name": "가을 행사", "facts": [{"text": "장소를 시청 앞 광장으로 정했다", "recording": 1, "at": 12.5}]}
          ]
        }
        """)

        #expect(content.entities.map(\.kind) == [.person, .project])
        #expect(content.entities.map(\.name) == ["김 대리", "가을 행사"])
        #expect(content.entities[0].facts == [
            DigestFact(text: "견적서를 금요일까지 보내기로 했다", source: DigestSource(recordingID: second.recordingID, time: 75)),
        ])
        #expect(content.entities[1].facts[0].source == DigestSource(recordingID: first.recordingID, time: 12.5))
    }

    @Test("entities가 없어도 읽힌다")
    func entitiesAreOptional() throws {
        #expect(try parse(#"{"diary": "a"}"#).entities.isEmpty)
    }

    @Test("출처가 없거나 없는 녹음을 가리키는 사실은 쪽지에 넣지 않는다")
    func dropsFactsWithoutSource() throws {
        let content = try parse("""
        {
          "diary": "a",
          "entities": [{"kind": "person", "name": "박 과장", "facts": [
            {"text": "출처 없음"},
            {"text": "없는 녹음", "recording": 9, "at": 3},
            {"text": "정상", "recording": 1, "at": 4}
          ]}]
        }
        """)

        #expect(content.entities.count == 1)
        #expect(content.entities[0].facts.map(\.text) == ["정상"])
    }

    @Test("사실이 하나도 남지 않은 항목, 이름이 빈 항목, 모르는 종류는 버린다")
    func dropsUnusableEntities() throws {
        let content = try parse("""
        {
          "diary": "a",
          "entities": [
            {"kind": "person", "name": "사실 없음", "facts": [{"text": "출처 없음"}]},
            {"kind": "person", "name": "  ", "facts": [{"text": "x", "recording": 1}]},
            {"kind": "company", "name": "회사", "facts": [{"text": "x", "recording": 1}]},
            {"kind": "person", "name": " 이 사원 ", "facts": [{"text": " 휴가를 냈다 ", "recording": 1}]}
          ]
        }
        """)

        #expect(content.entities.map(\.name) == ["이 사원"])
        #expect(content.entities[0].facts.map(\.text) == ["휴가를 냈다"])
    }

    @Test("entities 모양이 틀려도 일기, 할 일, 결정 사항은 읽는다")
    func malformedEntitiesDoNotBreakTheDigest() throws {
        let content = try parse(#"{"diary": "a", "todos": [{"text": "전화하기"}], "entities": "없음"}"#)
        #expect(content.diary == "a")
        #expect(content.todos.map(\.text) == ["전화하기"])
        #expect(content.entities.isEmpty)
    }

    @Test("일기가 비어 있으면 실패한다")
    func emptyDiaryFails() {
        #expect(throws: DigestParseError.emptyDiary) {
            try parse(#"{"diary": "   ", "todos": []}"#)
        }
    }

    @Test("diary 키가 없으면 어떤 항목이 없는지 알려준다")
    func missingDiaryNamesTheKey() {
        do {
            _ = try parse(#"{"todos": []}"#)
            Issue.record("실패해야 해요")
        } catch let error as DigestParseError {
            #expect(error == .invalidJSON("diary 항목이 없어요"))
        } catch {
            Issue.record("다른 에러: \(error)")
        }
    }

    @Test("JSON이 아니면 실패한다")
    func notJSONFails() {
        #expect(throws: DigestParseError.invalidJSON("JSON이 아니에요")) {
            try parse("죄송하지만 정리할 수 없어요")
        }
    }

    @Test("형식이 틀린 항목은 어느 경로인지 알려준다")
    func typeMismatchNamesThePath() {
        do {
            _ = try parse(#"{"diary": "a", "todos": [{"text": 5}]}"#)
            Issue.record("실패해야 해요")
        } catch let error as DigestParseError {
            if case .invalidJSON(let detail) = error {
                #expect(detail.contains("todos"))
            } else {
                Issue.record("다른 에러: \(error)")
            }
        } catch {
            Issue.record("다른 에러: \(error)")
        }
    }
}
