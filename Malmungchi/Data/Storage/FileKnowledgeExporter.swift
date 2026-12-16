import Foundation

/// 앱의 Digests·Transcripts·Wiki 마크다운을 고른 폴더의 `Digests/`·`Transcripts/`·`Wiki/`로 복사한다.
/// 앱용 json과 오디오는 복사하지 않는다. 우리가 만든 이름(날짜, 녹음 id)의 `.md`만 만들고 지운다.
/// 위키는 `Wiki/People`·`Wiki/Projects` 안의 `.md`만 다룬다(노트 이름이 파일 이름이라 이름 모양은 따지지 않는다).
final class FileKnowledgeExporter: KnowledgeExporting {
    private let digestsDirectory: URL
    private let transcriptsDirectory: URL
    private let wikiDirectory: URL
    private let fileManager: FileManager

    init(digestsDirectory: URL, transcriptsDirectory: URL, wikiDirectory: URL, fileManager: FileManager = .default) {
        self.digestsDirectory = digestsDirectory
        self.transcriptsDirectory = transcriptsDirectory
        self.wikiDirectory = wikiDirectory
        self.fileManager = fileManager
    }

    func export(to folder: URL, includeTranscripts: Bool) throws -> ExportReport {
        let digests = try mirror(
            from: digestsDirectory,
            to: folder.appendingPathComponent("Digests", isDirectory: true),
            namePattern: #"^\d{4}-\d{2}-\d{2}\.md$"#
        )
        let transcriptsTarget = folder.appendingPathComponent("Transcripts", isDirectory: true)
        let transcriptPattern = #"^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\.md$"#
        let transcripts: Int
        if includeTranscripts {
            transcripts = try mirror(from: transcriptsDirectory, to: transcriptsTarget, namePattern: transcriptPattern)
        } else {
            // 끄면 이미 복사한 원문도 지운다. 우리가 만든 이름만 지우고 사용자가 둔 파일은 그대로 둔다.
            try removeMatching(in: transcriptsTarget, namePattern: transcriptPattern, keeping: [])
            transcripts = 0
        }
        var notes = 0
        for kind in ["People", "Projects"] {
            notes += try mirror(
                from: wikiDirectory.appendingPathComponent(kind, isDirectory: true),
                to: folder.appendingPathComponent("Wiki/\(kind)", isDirectory: true),
                namePattern: #"\.md$"#
            )
        }
        return ExportReport(digests: digests, transcripts: transcripts, notes: notes)
    }

    /// 원본에 있는 파일은 복사하거나 덮어쓰고, 원본에서 사라진 파일은 복사본에서도 지운다.
    private func mirror(from source: URL, to target: URL, namePattern: String) throws -> Int {
        try fileManager.createDirectory(at: target, withIntermediateDirectories: true)
        let names = try matchingNames(in: source, namePattern: namePattern)
        for name in names {
            let data = try Data(contentsOf: source.appendingPathComponent(name))
            let destination = target.appendingPathComponent(name)
            if let existing = try? Data(contentsOf: destination), existing == data { continue }
            try data.write(to: destination, options: .atomic)
        }
        try removeMatching(in: target, namePattern: namePattern, keeping: Set(names))
        return names.count
    }

    private func removeMatching(in directory: URL, namePattern: String, keeping: Set<String>) throws {
        for name in try matchingNames(in: directory, namePattern: namePattern) where !keeping.contains(name) {
            try fileManager.removeItem(at: directory.appendingPathComponent(name))
        }
    }

    private func matchingNames(in directory: URL, namePattern: String) throws -> [String] {
        guard fileManager.fileExists(atPath: directory.path) else { return [] }
        return try fileManager.contentsOfDirectory(atPath: directory.path)
            .filter { $0.range(of: namePattern, options: .regularExpression) != nil }
            .sorted()
    }
}
