import Foundation
import Testing
@testable import MalmungchiMCPCore

@Suite("MemoryTools wiki")
struct WikiToolsTests {
    private func tools(_ folder: TempFolder) -> MemoryTools {
        MemoryTools(folder: KnowledgeFolder(root: folder.root))
    }

    /// 앱의 `MarkdownWikiFormatter`가 만드는 모양을 줄인 쪽지.
    private static func note(kind: String, name: String, aliases: [String] = [], facts: [String]) -> String {
        """
        ---
        type: \(kind)
        name: \(name)
        aliases: [\(aliases.joined(separator: ", "))]
        updated: 2026-12-01
        ---

        # \(name)

        ## 2026-12-01

        \(facts.map { "- \($0) [[AAAA|00:05]]" }.joined(separator: "\n"))
        """
    }

    private func makeFolder() throws -> TempFolder {
        let folder = try TempFolder()
        try folder.write("Wiki/People/김대리.md", Self.note(kind: "person", name: "김대리", aliases: ["대리님"], facts: ["견적서를 금요일까지 보내기로 했다", "휴가는 다음 주"]))
        try folder.write("Wiki/Projects/리뉴얼.md", Self.note(kind: "project", name: "리뉴얼", facts: ["디자인 시안 확정"]))
        return folder
    }

    @Test("위키 쪽지를 사람·프로젝트로 나눠 사실 개수와 함께 보여 준다")
    func listWiki() throws {
        let folder = try makeFolder()
        let result = tools(folder).call("list_wiki", arguments: [:])
        #expect(!result.isError)
        #expect(result.text == "사람\n김대리 · 사실 2\n\n프로젝트\n리뉴얼 · 사실 1")
    }

    @Test("kind로 한쪽만 볼 수 있다")
    func listWikiKind() throws {
        let folder = try makeFolder()
        let people = tools(folder).call("list_wiki", arguments: ["kind": "people"])
        #expect(people.text == "사람\n김대리 · 사실 2")
        #expect(tools(folder).call("list_wiki", arguments: ["kind": "x"]).isError)
    }

    @Test("위키가 비어 있으면 오류가 아니라 안내다")
    func listWikiEmpty() throws {
        let folder = try TempFolder()
        let result = tools(folder).call("list_wiki", arguments: [:])
        #expect(!result.isError)
        #expect(result.text.contains("아직 없어요"))
    }

    @Test("이름으로 쪽지를 읽는다. 띄어쓰기·님·다른 이름도 같은 쪽지로 본다", arguments: ["김대리", "김 대리", "김대리님", "대리님"])
    func getWikiNote(name: String) throws {
        let folder = try makeFolder()
        let result = tools(folder).call("get_wiki_note", arguments: ["name": name])
        #expect(!result.isError)
        #expect(result.text.contains("# 김대리"))
        #expect(result.text.contains("견적서를 금요일까지"))
    }

    @Test("없는 이름이나 경로를 빠져나가려는 이름은 오류다", arguments: ["박과장", "", "../Digests/2026-11-04", "People/김대리"])
    func getWikiNoteMissing(name: String) throws {
        let folder = try makeFolder()
        try folder.write("Digests/2026-11-04.md", "비밀")
        let result = tools(folder).call("get_wiki_note", arguments: ["name": name])
        #expect(result.isError)
        #expect(!result.text.contains("비밀"))
    }

    @Test("같은 이름이 사람과 프로젝트에 있으면 kind로 고른다")
    func getWikiNoteKind() throws {
        let folder = try makeFolder()
        try folder.write("Wiki/Projects/김대리.md", Self.note(kind: "project", name: "김대리", facts: ["프로젝트 쪽 사실"]))
        let project = tools(folder).call("get_wiki_note", arguments: ["name": "김대리", "kind": "projects"])
        #expect(project.text.contains("프로젝트 쪽 사실"))
        let person = tools(folder).call("get_wiki_note", arguments: ["name": "김대리", "kind": "people"])
        #expect(person.text.contains("견적서를 금요일까지"))
    }

    @Test("search는 위키도 찾고, scope로 위키만 볼 수 있다")
    func searchWiki() throws {
        let folder = try makeFolder()
        try folder.write("Digests/2026-12-01.md", TempFolder.digest(date: "2026-12-01", diary: "시안 이야기"))
        let all = tools(folder).call("search", arguments: ["query": "디자인 시안"])
        #expect(all.text.contains("Wiki/Projects/리뉴얼.md"))
        let wikiOnly = tools(folder).call("search", arguments: ["query": "시안", "scope": "wiki"])
        #expect(wikiOnly.text.contains("Wiki/Projects/리뉴얼.md"))
        #expect(!wikiOnly.text.contains("Digests/"))
    }
}
