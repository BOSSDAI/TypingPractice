import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct StructuredPassageTests {
    @Test("A dialogue keeps every turn and credits both authors")
    func dialogueKeepsAllTurnsAndBothAuthors() throws {
        let parent = WikiRevision(site: .wikisource, title: "會話集", id: 14, source: """
            {{Header|author=甲|author2=乙}}
            * [[/卷一|卷一]] 日常問答
            {{PD-old}}
            """)
        let edition = try #require(WikisourceEdition(parent))
        let page = WikiRevision(site: .wikisource, title: "會話集/卷一", id: 15, source: """
            * 在嗎？
            ----
            * 請問今天開門嗎？
            * 開門。您幾點來？
            * 下午三點。
            ----
            * 你呢？
            * https://example.org
            """)
        let length = try #require(PassageLengthSelection(upperBound: 50))

        let match = try #require(edition.conversation(in: page, length: length, excluding: []))

        #expect(match.text == "请问今天开门吗？\n开门。您几点来？\n下午三点。")
        #expect(match.metadata?.author == "甲、乙")
        #expect(match.metadata?.editionURL == parent.permalink)
        #expect(match.metadata?.url == page.permalink)
        #expect(edition.conversation(in: page, length: length, excluding: [match.text]) == nil)

        let changed = WikiRevision(site: .wikisource, title: page.title, id: 16,
            source: page.source + "\n{{Not-PD-US-old}}")

        #expect(edition.conversation(in: changed, length: length, excluding: []) == nil)
    }

    @Test("An encyclopedia preview uses a complete introductory paragraph")
    func keepStandaloneLeadParagraph() async throws {
        let client = MediaWikiClientStub()
        let page = WikiRevision(site: .wikipedia, title: "山谷", id: 18, source: """
            {{其他用途}}
            '''山谷'''由[[山地]]包圍。這是[[地形學|地形]]的一種。<ref>注</ref>

            ==交通==
            路。
            """)
        client.responseHandler = { _, _ in WikiBatch(pages: [page]) }
        var provider = OnlinePassageProvider(
            client: client, roots: [.encyclopedia: [.category("地形")]])
        let length = try #require(PassageLengthSelection(upperBound: 50))

        let result = try await provider.findPassage(
            preferredCategories: [], length: length, excluding: [])

        guard case .found(let match) = result else { Issue.record("Missing paragraph"); return }
        #expect(match.text == "山谷由山地包围。这是地形的一种。")
        #expect(match.metadata?.url == page.permalink)
        #expect(match.metadata?.attribution == "中文维基百科贡献者")
        #expect(match.isExcerpt)

        let long = WikiRevision(site: .wikipedia, title: page.title, id: 19,
            source: "'''山谷'''是地形。" + String(repeating: "長", count: 50) + "。")

        #expect(long.encyclopediaEntry(length: length, excluding: []) == nil)
    }

    @Test(
        "Navigation links and incomplete paragraphs are skipped",
        arguments: [
            "* '''山谷'''。", "'''山谷'''不是完整段落", "'''山谷'''见[[File:山谷]]。",
            "{{disambig}}\n'''山谷'''。", "'''別名'''。", "==标题==\n'''山谷'''。",
        ])
    func skipNavigationAndFragments(_ source: String) throws {
        let page = WikiRevision(site: .wikipedia, title: "山谷", id: 1, source: source)
        let length = try #require(PassageLengthSelection(upperBound: 50))

        #expect(page.encyclopediaEntry(length: length, excluding: []) == nil)
    }
}
