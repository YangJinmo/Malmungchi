import Foundation
import Testing
@testable import Malmungchi

extension ClaudeAPITests {
    @Suite("ClaudeQuestionAnswerer")
    struct ClaudeQuestionAnswererTests {
        private let recording = Fixtures.recording(at: Fixtures.date(2026, 12, 1, 9, 12), title: "비밀 제목")

        private var input: QuestionInput {
            QuestionInput(
                question: "견적서 언제까지랬지?",
                today: Fixtures.date(2026, 12, 9),
                excerpts: [QuestionExcerpt(
                    number: 1,
                    recording: recording,
                    segment: TranscriptSegment(start: 5, end: 9, text: "금요일까지 보낼게요.")
                )]
            )
        }

        private func makeAnswerer(key: String? = "sk-ant-test") -> ClaudeQuestionAnswerer {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [StubURLProtocol.self]
            return ClaudeQuestionAnswerer(
                apiKeys: InMemoryAPIKeyStore(key: key),
                session: URLSession(configuration: configuration),
                model: "test-model",
                timeZone: Fixtures.seoul
            )
        }

        private func reply(_ text: String, stopReason: String = "end_turn") -> StubURLProtocol.Reply {
            let body = try! JSONSerialization.data(withJSONObject: [
                "content": [["type": "thinking", "thinking": ""], ["type": "text", "text": text]],
                "stop_reason": stopReason,
            ])
            return StubURLProtocol.Reply(status: 200, body: body)
        }

        private let valid = #"{"found":true,"answer":"금요일이에요.","sources":[1]}"#

        @Test("구조화 출력 답을 읽는다")
        func success() async throws {
            StubURLProtocol.reset([reply(valid)])
            let result = try await makeAnswerer().answer(input)
            #expect(result == QuestionReply(found: true, answer: "금요일이에요.", sources: [1]))
        }

        @Test("질문·날짜·구간만 보내고 제목·id·파일 이름은 보내지 않는다")
        func requestContents() async throws {
            StubURLProtocol.reset([reply(valid)])
            _ = try await makeAnswerer().answer(input)

            let data = StubURLProtocol.requests[0].body
            let body = String(decoding: data, as: UTF8.self)
            #expect(body.contains("견적서 언제까지랬지?"))
            #expect(body.contains("금요일까지 보낼게요."))
            #expect(body.contains("[1] 2026-12-01"))
            #expect(body.contains("2026-12-09"))
            #expect(!body.contains("비밀 제목"))
            #expect(!body.contains(recording.id.uuidString))
            #expect(!body.contains(".m4a"))

            let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
            #expect(Set(json.keys) == ["model", "max_tokens", "system", "messages", "output_config"])
            let format = try #require((json["output_config"] as? [String: Any])?["format"] as? [String: Any])
            let schema = try #require(format["schema"] as? [String: Any])
            #expect(schema["additionalProperties"] as? Bool == false)
        }

        @Test("거절, 잘림, 읽을 수 없는 답을 구분한다", arguments: [
            ("{}", "refusal", QuestionError.refused),
            ("{\"found\":", "max_tokens", QuestionError.outputTooLong),
            ("모르겠어요", "end_turn", QuestionError.invalidResponse),
        ])
        func badReplies(text: String, stopReason: String, expected: QuestionError) async {
            StubURLProtocol.reset([reply(text, stopReason: stopReason)])
            await #expect(throws: expected) { try await makeAnswerer().answer(input) }
        }

        @Test("키가 없으면 보내지 않고, 401은 키 오류로 알린다")
        func keyErrors() async {
            StubURLProtocol.reset([])
            await #expect(throws: QuestionError.missingAPIKey) { try await makeAnswerer(key: nil).answer(input) }
            #expect(StubURLProtocol.requests.isEmpty)

            StubURLProtocol.reset([.init(status: 401)])
            await #expect(throws: QuestionError.unauthorized) { try await makeAnswerer().answer(input) }
        }
    }
}
