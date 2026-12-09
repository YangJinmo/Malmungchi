import Foundation

/// 도구 하나의 이름과 설명. MCP 규칙에 맞춘 모양으로 바꾸는 일은 실행 파일이 한다.
public struct ToolSpec: Equatable, Sendable {
    public struct Parameter: Equatable, Sendable {
        public let name: String
        public let description: String
        public let required: Bool
    }

    public let name: String
    public let description: String
    public let parameters: [Parameter]
    /// 이 서버의 도구는 모두 읽기 전용이다. 표시일 뿐이고, 진짜 보호는 쓰기 코드가 없다는 사실이다.
    public let readOnly = true
}

/// 도구를 실행한 결과. 오류도 글로 돌려주고, `isError`로 구분한다.
public struct ToolResult: Equatable, Sendable {
    public let text: String
    public let isError: Bool

    static func ok(_ text: String) -> ToolResult { ToolResult(text: text, isError: false) }
    static func failure(_ text: String) -> ToolResult { ToolResult(text: text, isError: true) }
}
