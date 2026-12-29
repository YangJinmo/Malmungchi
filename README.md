# 말뭉치 (Malmungchi) — 녹음 기반 세컨드 브레인

> **말뭉치**는 언어학에서 AI가 학습하는 텍스트 모음(corpus)을 뜻합니다. 하루하루 한 말이 쌓여 나만의 말뭉치가 되고, AI가 그걸로 나를 이해합니다.

하루 동안의 녹음(직접 녹음, 통화 녹음, 음성 메모)을 **기기 안에서** 받아쓰고, LLM이 일기·할 일·결정 사항·사람/프로젝트 위키로 정리해 주는 iOS 앱입니다.

> 지금은 **1주 차 MVP** 단계입니다: 녹음·가져오기 → 온디바이스 받아쓰기 → 날짜별 기록 → 재생(문장을 누르면 그 위치부터) → 옵시디언 호환 마크다운 저장.

## 왜 만드나

통화와 미팅이 많은데, 들은 내용과 할 일을 다시 정리하는 데 시간이 많이 듭니다. 녹음 → 받아쓰기 → 요약 → 할 일·문서로 바꾸는 과정을 매일 자동으로 돌리는 것이 목표입니다.

## 구조

```mermaid
flowchart LR
    subgraph Presentation
        LV[RecordingListView / ViewModel]
        DV[RecordingDetailView / ViewModel]
    end
    subgraph Domain
        UC[UseCases<br/>Record · Import · Transcribe · Delete]
        P[(Protocols<br/>RecordingRepository · TranscriptRepository<br/>AudioStorage · AudioRecording · AudioPlaying · Transcribing)]
        L[Logic<br/>RecordingGrouper · MarkdownTranscriptFormatter]
    end
    subgraph Data
        R[JSONRecordingRepository]
        T[FileTranscriptRepository]
        S[FileAudioStorage]
        A[AVAudioRecorderService]
        PL[AVAudioPlayerService]
        W[WhisperKitTranscriber]
    end
    LV --> UC
    DV --> UC
    UC --> P
    UC --> L
    R -.구현.-> P
    T -.구현.-> P
    S -.구현.-> P
    A -.구현.-> P
    PL -.구현.-> P
    W -.구현.-> P
```

- **Domain**은 다른 계층을 모릅니다. 구체 타입은 `AppContainer`(Composition Root)에서만 조립합니다.
- **생성자 주입 DI**로 연결하고, 테스트에서는 모든 저장소·녹음기·받아쓰기 엔진을 **Fake**로 바꿉니다.
- **받아쓰기는 WhisperKit**으로 기기 안에서 처리합니다. 오디오는 기기 밖으로 나가지 않습니다.

## 저장 위치

앱 `Documents/Malmungchi/` 아래에 저장되고, 파일 앱에서 보입니다.

```
Malmungchi/
├── recordings.json        # 녹음 메타데이터
├── Audio/<id>.m4a
├── Transcripts/
│   ├── <id>.json          # 앱용
│   └── <id>.md            # 옵시디언·LLM 위키용 (front matter + [mm:ss] 구간)
└── Digests/
    ├── <yyyy-MM-dd>.json  # 앱용
    └── <yyyy-MM-dd>.md    # 하루 정리 (일기·할 일·결정 사항, 출처는 [[녹음 id|mm:ss]] 링크)
```

`recordings.json`이 손상되면 조용히 버리지 않고 `recordings.corrupt-<timestamp>.json`으로 백업한 뒤 알립니다.

## 하루 정리 (2주 차)

- 날짜 머리글의 **하루 정리**에서 그 날 받아쓰기를 Claude로 정리합니다. 설정에서 API 키를 입력하면 기기 키체인에 저장됩니다.
- LLM에는 **받아쓴 글과 시각만** 보냅니다. 오디오·파일 이름·녹음 제목·기기 정보는 보내지 않습니다.
- 응답은 JSON 스키마를 지정한 구조화 출력으로 받고, 읽지 못하면 오류를 알려 주며 한 번만 다시 묻습니다.
- 할 일은 사용자가 고른 것만 iOS 미리알림에 넣습니다.
- API 키 발급 방법은 [Claude API 키 발급받기](docs/api-key-guide.md)에 단계별로 정리했습니다.

## 상황 분류와 일정 (캘린더·복사)

- 하루 정리를 만들면 Claude가 녹음마다 상황(병원, 회의·미팅, 통화, 일상, 기타)을 고릅니다. 하루 정리에 보내는 글 외에 따로 보내는 것은 없습니다.
- 녹음 화면에서 상황을 직접 고칠 수 있고, 직접 고른 상황은 다음 정리가 바꾸지 않습니다. 목록 왼쪽 위에서 상황별로 거를 수 있습니다.
- 하루 정리는 약속·예약 같은 **일정**도 따로 뽑습니다. "내일", "다음 주 화요일"은 그 날을 기준으로 날짜를 계산하고, 확실하지 않으면 날짜를 비워 둡니다.
- 날짜가 있는 일정은 **캘린더에 넣기**로 시스템 일정 화면을 미리 채워 엽니다. 저장은 사용자가 그 화면에서 직접 하고, 앱은 캘린더 권한을 묻지 않습니다(iOS 17의 EventKitUI).
- 캘린더·미리알림을 쓰지 않으면 할 일·일정을 하나씩 또는 모두 **복사**해 다른 앱에 붙여 넣을 수 있습니다.

## 기록 검색

- 목록의 검색창에서 제목과 받아쓰기를 찾습니다. 여러 단어는 모두 들어 있는 구간만 보여 줍니다.
- 구간을 누르면 상세 화면이 열리면서 그 위치부터 재생합니다.
- 검색은 기기 안에서만 처리하고 아무것도 보내지 않습니다.

## 기록에 질문하기

- 목록 위쪽의 **질문하기**에서 문장으로 물으면, 받아쓰기를 근거로 답하고 근거 구간을 보여 줍니다. 근거를 누르면 그 위치부터 재생합니다.
- 기기 안에서 관련 구간을 먼저 고르고, **질문과 그 구간(최대 12,000자)만** Claude에 보냅니다. 녹음 제목·파일 이름·오디오는 보내지 않습니다.
- "어제", "지난주", "이번 달" 같은 말은 기간으로 해석합니다.
- 두 글자 단위로 비교하므로, 뜻이 같고 글자가 다른 말("회의"/"미팅")은 못 찾을 수 있습니다.

## Claude에서 내 기록 읽기 (MCP 서버)

`MalmungchiMCP/`는 Mac의 Claude 앱·Claude Code가 하루 정리와 사람·프로젝트 위키 쪽지를 읽을 수 있게 해 주는 별도 프로그램이에요. 읽기만 하고, 인터넷에 접속하지 않아요. 만들고 등록하는 방법은 [MalmungchiMCP/README.md](MalmungchiMCP/README.md)에 있어요. 앱의 설정 → "Claude에서 내 기록 읽기"에서 복사할 폴더를 고르면 하루 정리와 위키 쪽지가 그 폴더에 복사돼요(받아쓰기 원문은 스위치를 켠 때만). 그 폴더가 Mac에 도착하는 방법(iCloud Drive 등)은 직접 고르세요. iCloud Drive 안이면 내용이 Apple 서버에도 올라가요.

## 공유 시트로 보내기

파일 앱·음성 메모 등에서 오디오를 공유할 때 **말뭉치**를 고르면, 확장이 파일을 앱 그룹 폴더(`Inbox`)에 복사만 하고 닫습니다. 앱을 열면(foreground) 가져오고, 자동 받아쓰기가 켜져 있으면 이어서 받아씁니다.

- 앱 그룹 `group.com.yangjinmo.Malmungchi`가 필요해서 **서명된 빌드**에서만 동작합니다. 서명 없는 빌드(CI)에서는 가져오기를 건너뜁니다.
- 확장은 메모리 제한 때문에 받아쓰기나 가져오기를 하지 않습니다.

## 실행

```bash
brew install xcodegen
xcodegen generate
open Malmungchi.xcodeproj
```

- iOS 17 이상, Xcode 16 이상 (Swift Testing 사용)
- 실기기에서 실행하려면 저장소 루트에 `Local.xcconfig`를 만들고 `DEVELOPMENT_TEAM = <팀 ID>` 한 줄을 넣어요. git에 올라가지 않고, `xcodegen generate`를 다시 해도 팀이 유지돼요.
- 처음 받아쓸 때 Whisper 모델을 내려받습니다(large-v3 turbo 약 600MB). 설정 화면에서 모델을 고를 수 있고, 디버그 빌드의 기본값은 base입니다.
- 시뮬레이터에서도 돌아가지만, 받아쓰기 속도는 실제 기기(Neural Engine)에서 확인해야 합니다.

## 테스트

```bash
xcodebuild test -project Malmungchi.xcodeproj -scheme Malmungchi \
  -destination "platform=iOS Simulator,name=<설치된 iPhone 시뮬레이터>"
```

| 대상 | 내용 |
|---|---|
| UseCase | 가져오기, 녹음 시작·종료, 받아쓰기 상태 전이(pending → inProgress → completed/failed), 삭제 |
| Logic | 서울 시각 기준 날짜 묶기, 타임스탬프 형식, 마크다운 출력 |
| Data | JSON 왕복, 손상 파일 백업, 받아쓰기 JSON·마크다운 저장·삭제 |
| ViewModel | 자동 받아쓰기, 녹음 흐름, 에러 표시, 삭제, 재생·이동·문장 탭 재생 |
| Playback | 재생 위치 → 현재 받아쓰기 구간 찾기 |

시뮬레이터 이름은 `xcrun simctl list devices available`로 확인합니다.

GitHub Actions가 `main` push와 PR마다 테스트를 돌립니다.

## 로드맵

- [x] **1주:** 녹음·가져오기, 온디바이스 받아쓰기, 저장, 테스트, CI
- [x] **2주:** LLM 정리 → 하루 일기·할 일·결정 사항, iOS 미리알림 연동, 공유 시트 확장(통화 녹음 바로 보내기)
- [x] **3주:** 사람·프로젝트 위키 자동 갱신(쪽지 만들기·보기·지우기·내보내기), 기록 검색·질문
- [ ] **4주:** MCP 서버(하루 정리·위키 읽기는 만들어 둠, Claude 앱에서 직접 써 보는 확인 남음), 데모 영상

## 원칙

- 본인이 참여한 대화만 녹음합니다. 남의 대화를 몰래 녹음하는 것은 불법입니다(통신비밀보호법).
- 오디오와 받아쓰기 원문은 기기에 남고, 2주 차부터 LLM에는 요약에 필요한 텍스트만 보냅니다.
