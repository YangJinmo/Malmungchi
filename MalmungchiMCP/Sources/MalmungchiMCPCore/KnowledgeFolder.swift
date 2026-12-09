import Foundation

/// 앱이 내보낸 폴더. 이 폴더 안의 마크다운 파일만 읽는다.
///
/// 바로가기 파일(심볼릭 링크)이나 `..`로 폴더 밖을 가리키는 파일은 없는 것으로 취급한다.
public struct KnowledgeFolder: Sendable {
    /// 바로가기를 모두 풀어 놓은 폴더 경로.
    public let root: URL
    /// 받아쓰기 원문(`Transcripts`)을 읽어도 되는지. 사용자가 켠 경우에만 true.
    public let includeTranscripts: Bool

    public init(root: URL, includeTranscripts: Bool = false) {
        self.root = root.resolvingSymlinksInPath().standardizedFileURL
        self.includeTranscripts = includeTranscripts
    }

    /// `<폴더>/<directory>/<name>`이 폴더 안의 일반 파일일 때만 돌려준다.
    func file(in directory: String, named name: String) -> URL? {
        contained(root.appendingPathComponent(directory).appendingPathComponent(name))
    }

    /// `<폴더>/<directory>` 안의 마크다운 파일. 이름은 바로가기를 풀기 전 이름이다.
    func markdownFiles(in directory: String) -> [(name: String, url: URL)] {
        let folder = root.appendingPathComponent(directory)
        let resolved = folder.resolvingSymlinksInPath().standardizedFileURL
        guard isInsideRoot(resolved),
              let entries = try? FileManager.default.contentsOfDirectory(atPath: resolved.path) else { return [] }
        return entries
            .filter { $0.hasSuffix(".md") }
            .sorted()
            .compactMap { name in
                guard let url = contained(folder.appendingPathComponent(name)) else { return nil }
                return (name, url)
            }
    }

    private func contained(_ url: URL) -> URL? {
        let resolved = url.resolvingSymlinksInPath().standardizedFileURL
        var isDirectory: ObjCBool = false
        guard isInsideRoot(resolved),
              FileManager.default.fileExists(atPath: resolved.path, isDirectory: &isDirectory),
              !isDirectory.boolValue else { return nil }
        return resolved
    }

    private func isInsideRoot(_ url: URL) -> Bool {
        url.path.hasPrefix(root.path + "/")
    }
}
