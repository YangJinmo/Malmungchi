import Foundation

/// 위키 쪽지를 옵시디언 호환 마크다운으로 바꾼다.
/// 사실 끝의 `[[<녹음 id>|mm:ss]]`는 `Transcripts/<id>.md`로 이어지고,
/// 사실 안에 다른 쪽지의 이름이 나오면 `[[People/이름|이름]]`으로 쪽지끼리 이어진다.
struct MarkdownWikiFormatter {
    var timeZone: TimeZone = .current

    /// 쪽지가 들어 있는 폴더 이름 (`Wiki/` 아래).
    static func folder(for kind: DigestEntityKind) -> String {
        switch kind {
        case .person: return "People"
        case .project: return "Projects"
        }
    }

    func format(_ note: WikiNote, others: [WikiNote]) -> String {
        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US_POSIX")
        day.timeZone = timeZone
        day.dateFormat = "yyyy-MM-dd"

        var lines = [
            "---",
            "type: \(note.kind.rawValue)",
            "name: \(Self.yaml(note.name))",
            "aliases: [\(note.aliases.map(Self.yaml).joined(separator: ", "))]",
            "updated: \(day.string(from: note.updatedAt))",
            "---",
            "",
            "# \(Self.singleLine(note.name))",
        ]

        let linkable = others
            .filter { !($0.kind == note.kind && $0.name == note.name) && $0.name.count >= 2 }
            .sorted { $0.name.count > $1.name.count }

        var currentDay: Date?
        for fact in note.facts {
            if currentDay != fact.date {
                currentDay = fact.date
                lines += ["", "## \(day.string(from: fact.date))", ""]
            }
            let text = Self.link(Self.singleLine(fact.text), to: linkable)
            lines.append("- \(text) \(Self.link(fact.source))")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// 사실 안에 나온 다른 쪽지의 이름을 링크로 바꾼다. 긴 이름부터 찾고, 쪽지마다 처음 한 번만 바꾼다.
    private static func link(_ text: String, to others: [WikiNote]) -> String {
        var result = text
        var replacements: [(token: String, link: String)] = []
        for other in others {
            guard let range = result.range(of: other.name) else { continue }
            let token = "\u{1}\(replacements.count)\u{1}"
            result.replaceSubrange(range, with: token)
            let target = "\(folder(for: other.kind))/\(WikiNaming.fileName(for: other.name))"
            replacements.append((token, "[[\(target)|\(other.name)]]"))
        }
        for replacement in replacements {
            result = result.replacingOccurrences(of: replacement.token, with: replacement.link)
        }
        return result
    }

    private static func link(_ source: DigestSource) -> String {
        let label = source.time.map(MarkdownTranscriptFormatter.timestamp) ?? "녹음"
        return "[[\(source.recordingID.uuidString)|\(label)]]"
    }

    /// front matter 값. 구분 글자가 들어 있으면 따옴표로 감싼다.
    private static func yaml(_ value: String) -> String {
        let text = singleLine(value)
        let special = CharacterSet(charactersIn: ":#[]{},\"'&*!|>%@`")
        let needsQuotes = text.isEmpty || text.rangeOfCharacter(from: special) != nil
        guard needsQuotes else { return text }
        let escaped = text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }

    private static func singleLine(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
