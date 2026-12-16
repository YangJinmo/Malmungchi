# malmungchi-mcp

Mac의 **Claude 앱**이나 **Claude Code**에서 말뭉치 기록(하루 정리)을 읽을 수 있게 해 주는 작은 프로그램이에요. 설계는 [MCP 서버 설계](../docs/superpowers/specs/2026-12-10-mcp-server-design.md)에 있어요.

- **읽기만 해요.** 파일을 만들거나 고치거나 지우지 않아요.
- 인터넷에 접속하지 않아요. 지정한 폴더 안의 마크다운 파일만 읽어요.
- 폴더 밖을 가리키는 `..`나 바로가기 파일은 읽지 않아요.
- 받아쓰기 원문은 `--include-transcripts`를 붙였을 때만 읽어요.

> 앱의 설정 → "Claude에서 내 기록 읽기"에서 복사할 폴더를 고르면 `Digests/`(와 원문 스위치를 켠 때의 `Transcripts/`)가 그 폴더에 채워져요. 그 폴더가 Mac에 오게 하는 방법(iCloud Drive, 옵시디언 동기화 등)은 직접 고르세요.

## 만들기

Xcode 16.3 이상(Swift 6.1 이상)이 필요해요.

```bash
cd MalmungchiMCP
swift build -c release
```

실행 파일은 `MalmungchiMCP/.build/release/malmungchi-mcp`에 생겨요.

## 폴더 모양

읽을 폴더는 이런 모양이어야 해요(앱이 만드는 `Documents/Malmungchi`와 같아요).

```
<폴더>/
├── Digests/<yyyy-MM-dd>.md       # 하루 정리
└── Transcripts/<녹음 id>.md      # 받아쓰기 원문 (--include-transcripts를 켰을 때만 읽어요)
```

## Claude Code에 등록하기

경로는 실제 위치로 바꿔 주세요.

```bash
claude mcp add malmungchi -- /경로/MalmungchiMCP/.build/release/malmungchi-mcp /경로/말뭉치-폴더
```

받아쓰기 원문까지 읽게 하려면 끝에 `--include-transcripts`를 붙여요. 모든 프로젝트에서 쓰려면 `--scope user`를 `malmungchi` 앞에 붙여요.

## Claude 앱(데스크톱)에 등록하기

`~/Library/Application Support/Claude/claude_desktop_config.json`에 아래를 넣고 앱을 다시 시작해요.

```json
{
  "mcpServers": {
    "malmungchi": {
      "command": "/경로/MalmungchiMCP/.build/release/malmungchi-mcp",
      "args": ["/경로/말뭉치-폴더"]
    }
  }
}
```

## 도구

| 도구 | 하는 일 |
|---|---|
| `list_digests` | 날짜별 하루 정리 목록과 할 일·결정 개수. `from`, `to`(yyyy-MM-dd)로 기간을 줄일 수 있어요 |
| `get_digest` | 그 날의 하루 정리 읽기 (`date`) |
| `list_wiki` | 사람·프로젝트 위키 쪽지 목록과 사실 개수. `kind`(people, projects)로 한쪽만 볼 수 있어요 |
| `get_wiki_note` | 이름으로 쪽지 하나 읽기 (`name`, 선택 `kind`). 띄어쓰기·끝의 "님"·별칭이 달라도 찾아요 |
| `search` | 단어로 찾기. 파일, 줄 번호, 앞뒤 한 줄을 점수 순으로(최대 20개). `scope`: `all`(기본), `digests`, `wiki`, `transcripts` |
| `get_transcript` | 받아쓰기 원문 읽기 (`id`). `--include-transcripts`를 켰을 때만 나타나요 |

찾기는 두 글자씩 잘라 비교해서 "견적서를"에도 "견적서"가 걸려요. 뜻이 같고 글자가 다른 말("회의"/"미팅")은 못 찾아요.

## 테스트

```bash
cd MalmungchiMCP
swift test
```

## 문제가 생기면

- 서버가 시작할 때 폴더를 못 찾으면 `폴더를 찾을 수 없어요`라고 표준 오류에 써요. Claude Code는 `/mcp`에서, Claude 앱은 MCP 로그에서 볼 수 있어요.
- 표준 출력에는 Claude와 주고받는 규칙 메시지만 나와요. 직접 실행해서 보려면 `2>/dev/null`로 오류 출력을 가려요.
