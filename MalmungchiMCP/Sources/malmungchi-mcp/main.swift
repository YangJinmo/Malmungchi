import Foundation
import MCP
import MalmungchiMCPCore

// 표준 출력은 Claude와 주고받는 규칙 메시지 전용이다. 사람이 읽을 글은 모두 표준 오류로 쓴다.
func log(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}

let usage = """
사용법: malmungchi-mcp <내보내기 폴더> [--include-transcripts]

  <내보내기 폴더>        앱이 하루 정리 등을 복사해 둔 폴더
  --include-transcripts  받아쓰기 원문(Transcripts)도 읽게 합니다. 기본은 끔
"""

var arguments = Array(CommandLine.arguments.dropFirst())
if arguments.contains("--help") || arguments.contains("-h") {
    log(usage)
    exit(0)
}
let includeTranscripts = arguments.contains("--include-transcripts")
arguments.removeAll { $0 == "--include-transcripts" }

guard arguments.count == 1 else {
    log(usage)
    exit(2)
}

let rootPath = (arguments[0] as NSString).expandingTildeInPath
var isDirectory: ObjCBool = false
guard FileManager.default.fileExists(atPath: rootPath, isDirectory: &isDirectory), isDirectory.boolValue else {
    log("폴더를 찾을 수 없어요: \(rootPath)")
    exit(2)
}

let tools = MemoryTools(folder: KnowledgeFolder(
    root: URL(fileURLWithPath: rootPath, isDirectory: true),
    includeTranscripts: includeTranscripts
))

@Sendable func mcpTool(_ spec: ToolSpec) -> Tool {
    var properties: [String: Value] = [:]
    for parameter in spec.parameters {
        properties[parameter.name] = .object(["type": "string", "description": .string(parameter.description)])
    }
    let required = spec.parameters.filter(\.required).map { Value.string($0.name) }
    return Tool(
        name: spec.name,
        description: spec.description,
        inputSchema: .object([
            "type": "object",
            "properties": .object(properties),
            "required": .array(required),
        ]),
        annotations: .init(readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false)
    )
}

let server = Server(
    name: "malmungchi",
    version: "0.1.0",
    instructions: "말뭉치 앱에서 내보낸 하루 정리, 사람·프로젝트 위키 쪽지(와 켠 경우 받아쓰기)를 읽는 도구입니다. 모두 읽기 전용입니다.",
    capabilities: .init(tools: .init(listChanged: false))
)

await server.withMethodHandler(ListTools.self) { _ in
    .init(tools: tools.specs.map(mcpTool))
}

await server.withMethodHandler(CallTool.self) { params in
    var strings: [String: String] = [:]
    for (key, value) in params.arguments ?? [:] {
        if let text = value.stringValue { strings[key] = text }
    }
    let result = tools.call(params.name, arguments: strings)
    return .init(content: [.text(text: result.text, annotations: nil, _meta: nil)], isError: result.isError)
}

log("malmungchi-mcp 시작: \(rootPath)" + (includeTranscripts ? " (받아쓰기 원문 포함)" : ""))
try await server.start(transport: StdioTransport())
await server.waitUntilCompleted()
