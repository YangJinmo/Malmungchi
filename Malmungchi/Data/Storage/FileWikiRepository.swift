import Foundation

/// 위키 쪽지를 `People/<이름>.json`·`.md`, `Projects/<이름>.json`·`.md`로 저장한다.
/// json은 앱이 읽는 용, md는 옵시디언 같은 곳에서 읽는 용이다. 지운 이름 목록은 `ignored.json`에 둔다.
final class FileWikiRepository: WikiRepository {
    private let directory: URL
    private let fileManager: FileManager
    private let formatter: MarkdownWikiFormatter

    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    init(
        directory: URL,
        formatter: MarkdownWikiFormatter = MarkdownWikiFormatter(),
        fileManager: FileManager = .default
    ) throws {
        self.directory = directory
        self.formatter = formatter
        self.fileManager = fileManager
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// 읽을 수 없는 파일은 건너뛰고 그대로 둔다. 하나가 깨져도 나머지 쪽지는 보인다.
    func notes() throws -> [WikiNote] {
        var result: [WikiNote] = []
        for kind in [DigestEntityKind.person, .project] {
            let folder = folderURL(for: kind)
            guard let names = try? fileManager.contentsOfDirectory(atPath: folder.path) else { continue }
            for name in names.sorted() where name.hasSuffix(".json") {
                guard let data = try? Data(contentsOf: folder.appendingPathComponent(name)),
                      let note = try? decoder.decode(WikiNote.self, from: data),
                      note.kind == kind else { continue }
                result.append(note)
            }
        }
        return result.sorted { $0.updatedAt > $1.updatedAt }
    }

    func save(_ note: WikiNote) throws {
        let folder = folderURL(for: note.kind)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        let others = try notes()

        try encoder.encode(note).write(to: fileURL(for: note, extension: "json"), options: .atomic)
        try Data(formatter.format(note, others: others).utf8).write(to: fileURL(for: note, extension: "md"), options: .atomic)
    }

    func delete(_ note: WikiNote) throws {
        for ext in ["json", "md"] {
            let url = fileURL(for: note, extension: ext)
            if fileManager.fileExists(atPath: url.path) { try fileManager.removeItem(at: url) }
        }
    }

    func ignoredKeys() throws -> Set<String> {
        let url = ignoredURL
        guard fileManager.fileExists(atPath: url.path) else { return [] }
        return Set(try JSONDecoder().decode([String].self, from: Data(contentsOf: url)))
    }

    func addIgnoredKey(_ key: String) throws {
        var keys = try ignoredKeys()
        guard keys.insert(key).inserted else { return }
        try encoder.encode(keys.sorted()).write(to: ignoredURL, options: .atomic)
    }

    private var ignoredURL: URL { directory.appendingPathComponent("ignored.json") }

    private func folderURL(for kind: DigestEntityKind) -> URL {
        directory.appendingPathComponent(MarkdownWikiFormatter.folder(for: kind), isDirectory: true)
    }

    private func fileURL(for note: WikiNote, extension ext: String) -> URL {
        folderURL(for: note.kind).appendingPathComponent("\(WikiNaming.fileName(for: note.name)).\(ext)")
    }
}
