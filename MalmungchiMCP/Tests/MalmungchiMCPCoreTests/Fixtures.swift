import Foundation

/// 테스트마다 새 임시 폴더를 만들어, 앱이 내보낸 폴더 모양을 흉내 낸다.
final class TempFolder {
    let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("malmungchi-mcp-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    @discardableResult
    func write(_ relativePath: String, _ text: String) throws -> URL {
        let url = root.appendingPathComponent(relativePath)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
        return url
    }

    func symlink(_ relativePath: String, to target: URL) throws {
        let url = root.appendingPathComponent(relativePath)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: url, withDestinationURL: target)
    }

    /// 앱의 `MarkdownDigestFormatter`가 만드는 모양을 줄인 하루 정리.
    static func digest(date: String, todos: Int = 1, decisions: Int = 0, diary: String) -> String {
        """
        ---
        date: \(date)
        generated: \(date)T21:00:00+09:00
        model: claude-sonnet-5-5
        todos: \(todos)
        decisions: \(decisions)
        ---

        # \(date) 하루 정리

        ## 일기

        \(diary)

        ## 할 일

        - [ ] 견적서 보내기 (금요일까지) [[AAAA|00:05]]
        """
    }
}
