# 기록에 질문하기 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** 문장으로 물으면 받아쓰기를 근거로 답하고, 근거 구간부터 재생한다.

**Architecture:** 기기 안의 순수 로직이 관련 구간을 고르고, 그 구간만 `QuestionAnswering` 구현(Claude)에 보낸다. HTTP 호출은 하루 정리와 공유한다.

**Tech Stack:** SwiftUI, Swift Testing, Claude Messages API(raw HTTP, structured output)

**Spec:** `docs/superpowers/specs/2026-12-07-ask-records-design.md`

## Global Constraints

- Domain은 Foundation만 안다. 구체 타입은 `AppContainer`에서만 조립한다.
- 보내는 받아쓰기는 12,000자까지. 제목·id·파일 이름·기기 정보는 보내지 않는다.
- 모델 `claude-sonnet-5-5`, `tool_choice` 금지, `output_config.format` 사용.
- 문구는 한국어 "~해요". 커밋은 Conventional Commits.

## Review Focus

- 질문 말투("뭐였지", "언제까지랬지")가 점수를 흐리지 않아야 한다 → Task 2
- 빈 질문은 Claude를 부르지 않는다 → Task 3
- 받아쓰기 파일 하나가 깨져도 답해야 한다 → Task 3
- 묻는 중에 다시 눌러도 한 번만 보낸다 → Task 4
- 상한보다 긴 구간 하나가 있어도 나머지는 담는다 → Task 2

---

### Task 1: Claude 호출 분리 (refactor)

**Files:** Create `Malmungchi/Data/Claude/ClaudeClient.swift`; Modify `Malmungchi/Data/Digest/ClaudeDigestGenerator.swift`

**Produces:** `struct ClaudeClient { init(session: URLSession); static func makeSession() -> URLSession; func send(_ body: [String: Any], apiKey: String) async throws -> [String: Any]; static func text(of response: [String: Any]) -> String? }`, `enum ClaudeClientError { unauthorized, rateLimited, network(String), requestFailed(status: Int, message: String?), notJSON(String) }`

- [ ] 옮기고, 하루 정리는 `ClaudeClientError`를 `DigestGenerationError`로 바꾼다
- [ ] 기존 테스트 통과 → `refactor(digest): extract the Claude HTTP client`

### Task 2: 구간 고르기

**Files:** Create `Malmungchi/Domain/Entities/Question.swift`, `Malmungchi/Domain/Logic/QuestionPeriod.swift`, `Malmungchi/Domain/Logic/SegmentSelector.swift`; Test `MalmungchiTests/SegmentSelectorTests.swift`

**Produces:**
- `QuestionExcerpt { number: Int; recording: Recording; segment: TranscriptSegment }`
- `QuestionPeriod.parse(_ question: String, now: Date, calendar: Calendar) -> (interval: DateInterval?, remainder: String)`
- `SegmentSelector { calendar; maxCharacters = 12_000; select(question:from: [(recording: Recording, segments: [TranscriptSegment])], now:) -> [QuestionExcerpt] }` (시간순, 1부터 번호)

- [ ] 실패 테스트: 기간 7종 해석, 조사 붙은 단어 찾기, 앞뒤 구간 포함·중복 없음, 기간 밖 제외, 상한, 긴 구간 건너뛰기, 질문 말투 무시, 관련 없으면 빈 배열, 기간만 물으면 최신순
- [ ] 구현 → 통과 → `feat(ask): pick the transcript segments for a question`

### Task 3: UseCase와 Claude 답변기

**Files:** Create `Malmungchi/Domain/Services/QuestionAnswering.swift`, `Malmungchi/Domain/UseCases/AskUseCases.swift`, `Malmungchi/Data/Claude/ClaudeQuestionAnswerer.swift`; Test `MalmungchiTests/AskRecordsTests.swift`, `MalmungchiTests/ClaudeQuestionAnswererTests.swift`; Modify `Fakes.swift`

**Produces:**
- `QuestionInput { question; today: Date; excerpts }`, `QuestionReply { found: Bool; answer: String; sources: [Int] }`
- `protocol QuestionAnswering { func answer(_ input: QuestionInput) async throws -> QuestionReply }`, `enum QuestionError: LocalizedError`
- `enum AskOutcome { noRelevantRecords, notFound(sentCount: Int), answered(text: String, sources: [QuestionExcerpt], sentCount: Int) }`
- `AskRecordsUseCase { recordings, transcripts, answerer, selector, now; execute(question: String) async throws -> AskOutcome }`

- [ ] 실패 테스트: 빈 질문·관련 없음이면 호출 안 함, 깨진 받아쓰기 건너뛰기, 없는 출처 번호 버리기, 근거 0개면 notFound, 요청에 제목·id 없음, `tool_choice` 없음, 거절·잘림·401
- [ ] 구현 → 통과 → `feat(ask): answer a question from the picked segments`

### Task 4: 화면

**Files:** Create `Malmungchi/Presentation/Ask/AskViewModel.swift`, `AskView.swift`; Modify `AppContainer.swift`, `MalmungchiApp.swift`, `RecordingListView.swift`, `README.md`; Test `MalmungchiTests/AskViewModelTests.swift`

**Produces:** `AskViewModel { question; outcome; isAsking; errorMessage; canAsk; ask() async }`, `AppContainer.makeAskViewModel()`

- [ ] 실패 테스트: 답 상태, 에러 메시지, 빈 질문이면 `canAsk == false`, 중복 호출 한 번
- [ ] 구현, 근거는 `SearchHit`으로 이동 → 전체 테스트·시뮬레이터 확인 → `feat(ask): add the question screen`
