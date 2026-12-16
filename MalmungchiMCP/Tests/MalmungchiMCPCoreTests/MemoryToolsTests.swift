import Foundation
import Testing
@testable import MalmungchiMCPCore

@Suite("MemoryTools")
struct MemoryToolsTests {
    private func tools(_ folder: TempFolder, transcripts: Bool = false) -> MemoryTools {
        MemoryTools(folder: KnowledgeFolder(root: folder.root, includeTranscripts: transcripts))
    }

    // MARK: 도구 목록

    @Test("도구는 모두 읽기 전용이고, 받아쓰기 도구는 켰을 때만 보인다")
    func specs() throws {
        let folder = try TempFolder()
        let off = tools(folder).specs
        #expect(off.map(\.name) == ["list_digests", "get_digest", "list_wiki", "get_wiki_note", "search"])
        #expect(off.allSatisfy { $0.readOnly })
        #expect(tools(folder, transcripts: true).specs.map(\.name).contains("get_transcript"))
    }

    // MARK: list_digests

    @Test("하루 정리를 최신 날짜부터 할 일·결정 개수와 함께 보여 준다")
    func listDigests() throws {
        let folder = try TempFolder()
        try folder.write("Digests/2026-11-04.md", TempFolder.digest(date: "2026-11-04", todos: 2, decisions: 1, diary: "a"))
        try folder.write("Digests/2026-11-06.md", TempFolder.digest(date: "2026-11-06", todos: 0, decisions: 3, diary: "b"))
        try folder.write("Digests/notes.txt", "무시")

        let result = tools(folder).call("list_digests", arguments: [:])

        #expect(!result.isError)
        #expect(result.text == "2026-11-06 · 할 일 0 · 결정 3\n2026-11-04 · 할 일 2 · 결정 1")
    }

    @Test("기간으로 줄인다. 양 끝 날짜는 포함한다")
    func listDigestsRange() throws {
        let folder = try TempFolder()
        for day in ["2026-11-03", "2026-11-04", "2026-11-05", "2026-11-06"] {
            try folder.write("Digests/\(day).md", TempFolder.digest(date: day, diary: "x"))
        }

        let result = tools(folder).call("list_digests", arguments: ["from": "2026-11-04", "to": "2026-11-05"])

        #expect(result.text.contains("2026-11-04") && result.text.contains("2026-11-05"))
        #expect(!result.text.contains("2026-11-03") && !result.text.contains("2026-11-06"))
    }

    @Test("하루 정리가 없으면 오류가 아니라 안내를 돌려준다")
    func listDigestsEmpty() throws {
        let result = tools(try TempFolder()).call("list_digests", arguments: [:])
        #expect(!result.isError)
        #expect(result.text.contains("아직 없어요"))
    }

    @Test("날짜 모양이 틀리면 오류다", arguments: ["어제", "2026-13-40", "2026/11/04", "../x"])
    func badRange(value: String) throws {
        let result = tools(try TempFolder()).call("list_digests", arguments: ["from": value])
        #expect(result.isError)
    }

    // MARK: get_digest

    @Test("그 날 하루 정리를 그대로 읽는다")
    func getDigest() throws {
        let folder = try TempFolder()
        let text = TempFolder.digest(date: "2026-11-04", diary: "견적서를 보내기로 했다")
        try folder.write("Digests/2026-11-04.md", text)

        let result = tools(folder).call("get_digest", arguments: ["date": "2026-11-04"])

        #expect(!result.isError)
        #expect(result.text == text)
    }

    @Test("없는 날짜나 틀린 날짜는 오류다", arguments: ["2026-11-09", "", "../Transcripts/a", "2026-11-04/../../x"])
    func getDigestErrors(date: String) throws {
        let folder = try TempFolder()
        try folder.write("Digests/2026-11-04.md", TempFolder.digest(date: "2026-11-04", diary: "x"))
        try folder.write("secret.md", "비밀")

        let result = tools(folder).call("get_digest", arguments: ["date": date])

        #expect(result.isError)
        #expect(!result.text.contains("비밀"))
    }

    // MARK: search

    @Test("조사가 붙은 말도 찾고, 파일과 줄 번호와 앞뒤 줄을 알려 준다")
    func searchParticles() throws {
        let folder = try TempFolder()
        try folder.write("Digests/2026-11-04.md", "첫 줄\n견적서를 금요일까지 보내기로 했다\n마지막 줄\n")

        let result = tools(folder).call("search", arguments: ["query": "견적은"])

        #expect(!result.isError)
        #expect(result.text.contains("Digests/2026-11-04.md:2"))
        #expect(result.text.contains("견적서를 금요일까지 보내기로 했다"))
        #expect(result.text.contains("첫 줄") && result.text.contains("마지막 줄"))
    }

    @Test("점수가 높은 줄이 먼저 나온다")
    func searchRanking() throws {
        let folder = try TempFolder()
        try folder.write("Digests/2026-11-04.md", "견적 이야기\n견적서 금액 이야기\n")

        let result = tools(folder).call("search", arguments: ["query": "견적서 금액"])

        let high = try #require(result.text.range(of: "견적서 금액 이야기"))
        let low = try #require(result.text.range(of: "[Digests/2026-11-04.md:1]"))
        #expect(high.lowerBound < low.lowerBound)
    }

    @Test("못 찾으면 오류가 아니라 못 찾았다고 알린다")
    func searchNothing() throws {
        let folder = try TempFolder()
        try folder.write("Digests/2026-11-04.md", "점심 이야기\n")

        let result = tools(folder).call("search", arguments: ["query": "견적서"])

        #expect(!result.isError)
        #expect(result.text.contains("찾지 못했어요"))
    }

    @Test("빈 검색어는 오류다", arguments: ["", "   ", "?!"])
    func searchEmptyQuery(query: String) throws {
        #expect(tools(try TempFolder()).call("search", arguments: ["query": query]).isError)
    }

    @Test("받아쓰기는 켜지 않으면 찾지 않고, 범위로 고를 수도 없다")
    func searchTranscriptsOff() throws {
        let folder = try TempFolder()
        try folder.write("Transcripts/AAAA.md", "견적서 비밀 이야기\n")
        try folder.write("Digests/2026-11-04.md", "점심\n")

        let all = tools(folder).call("search", arguments: ["query": "견적서"])
        let scoped = tools(folder).call("search", arguments: ["query": "견적서", "scope": "transcripts"])

        #expect(!all.text.contains("비밀"))
        #expect(scoped.isError)
        #expect(!scoped.text.contains("비밀"))
    }

    @Test("받아쓰기를 켜면 받아쓰기도 찾는다")
    func searchTranscriptsOn() throws {
        let folder = try TempFolder()
        try folder.write("Transcripts/AAAA.md", "견적서 이야기\n")

        let result = tools(folder, transcripts: true).call("search", arguments: ["query": "견적서", "scope": "transcripts"])

        #expect(result.text.contains("Transcripts/AAAA.md:1"))
    }

    @Test("결과가 많아도 개수와 글자 수에 상한이 있다")
    func searchLimits() throws {
        let folder = try TempFolder()
        let line = "견적서 " + String(repeating: "가", count: 400)
        try folder.write("Digests/2026-11-04.md", Array(repeating: line, count: 200).joined(separator: "\n"))

        let result = tools(folder).call("search", arguments: ["query": "견적서"])

        #expect(result.text.count <= MemoryTools.maxOutputCharacters)
        #expect(result.text.components(separatedBy: "[Digests/").count - 1 <= MemoryTools.maxSearchResults)
    }

    // MARK: get_transcript

    @Test("받아쓰기를 켜지 않으면 읽을 수 없다")
    func transcriptOff() throws {
        let folder = try TempFolder()
        try folder.write("Transcripts/\(Self.id).md", "녹음 속 이야기")

        let result = tools(folder).call("get_transcript", arguments: ["id": Self.id])

        #expect(result.isError)
        #expect(!result.text.contains("녹음 속 이야기"))
    }

    @Test("받아쓰기를 켜면 id로 읽는다. id 모양이 아니면 오류다")
    func transcriptOn() throws {
        let folder = try TempFolder()
        try folder.write("Transcripts/\(Self.id).md", "녹음 속 이야기")
        try folder.write("secret.md", "비밀")
        let on = tools(folder, transcripts: true)

        #expect(on.call("get_transcript", arguments: ["id": Self.id]).text == "녹음 속 이야기")
        for bad in ["../secret", "", "AAAA", "\(Self.id)/../../secret"] {
            let result = on.call("get_transcript", arguments: ["id": bad])
            #expect(result.isError)
            #expect(!result.text.contains("비밀"))
        }
    }

    // MARK: 폴더 밖 차단

    @Test("폴더 밖을 가리키는 바로가기 파일은 읽지도 찾지도 않는다")
    func symlinkEscape() throws {
        let outside = try TempFolder()
        let secret = try outside.write("secret.md", "견적서 비밀\n")
        let folder = try TempFolder()
        try folder.write("Digests/2026-11-04.md", TempFolder.digest(date: "2026-11-04", diary: "x"))
        try folder.symlink("Digests/2026-11-05.md", to: secret)
        try folder.symlink("Transcripts", to: outside.root)

        let direct = tools(folder, transcripts: true).call("get_digest", arguments: ["date": "2026-11-05"])
        let listed = tools(folder, transcripts: true).call("list_digests", arguments: [:])
        let found = tools(folder, transcripts: true).call("search", arguments: ["query": "견적서"])

        #expect(direct.isError)
        #expect(!direct.text.contains("비밀"))
        #expect(!listed.text.contains("2026-11-05"))
        #expect(!found.text.contains("비밀"))
    }

    // MARK: 알 수 없는 도구

    @Test("모르는 도구 이름은 오류다")
    func unknownTool() throws {
        #expect(tools(try TempFolder()).call("delete_everything", arguments: [:]).isError)
    }

    private static let id = "8A5B0C34-6F0E-4D3A-9C2B-1E7D5F3A9B10"
}
