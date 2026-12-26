import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct IndependentPassageSearchTests {
    @Test("Wikipedia alone can fail over to a versioned Chinese definition")
    func switchEncyclopedia() async throws {
        let wiki = CatalogStub()
        wiki.responseHandler = { _, _ in throw URLError(.timedOut) }
        var provider = WikiPassageProvider(
            client: wiki, alternative: IndependentPassageSearch(download: glossaryFixture))
        let length = try #require(PassageLengthSelection(upperBound: 50))

        let result = try await provider.findPassage(
            preferredCategories: [.encyclopedia], length: length, excluding: [])

        guard case .found(let entry) = result else {
            Issue.record("Missing definition")
            return
        }
        #expect(wiki.requestedQueries.count == 1)
        #expect(entry.category == .encyclopedia)
        #expect(entry.text == "测试用于验证行为。")
        #expect(entry.metadata?.url.path.contains("/blob/tree/") == true)
    }

    @Test(
        "Both translated categories use the same credited catalog and preserve their genre",
        arguments: [PassageCategory.foreignFiction, .foreignProse])
    func translate(_ category: PassageCategory) async throws {
        let wiki = CatalogStub()
        wiki.responseHandler = { _, _ in throw URLError(.timedOut) }
        let alternative = IndependentPassageSearch { url in
            switch url.lastPathComponent {
            case "HEAD":
                return Data(
                    """
                    {"sha":"root","truncated":false,"tree":[
                    {"type":"blob","path":"zh/README.md","sha":"index"},
                    {"type":"blob","path":"zh/4567_旅行.md","sha":"story","size":240}]}
                    """.utf8)
            case "index":
                return blob(
                    "index",
                    "4567 | 旅行 | HTML | [CC-BY](https://creativecommons.org/licenses/by/3.0/)")
            case "story":
                let text = category == .foreignFiction ? "从前有一只鸟。" : "我在海边长大。"
                return blob(
                    "story",
                    "# 旅行\n##\n\(text)\n##\n* License: [CC-BY]\n* Text: A\n* Translation: 甲\n* Language: zh"
                )
            default:
                throw URLError(.badURL)
            }
        }
        var provider = WikiPassageProvider(client: wiki, alternative: alternative)
        let length = try #require(PassageLengthSelection(upperBound: 50))

        let result = try await provider.findPassage(
            preferredCategories: [category], length: length, excluding: [])

        guard case .found(let entry) = result else {
            Issue.record("Missing translation")
            return
        }
        #expect(entry.category == category)
        #expect(entry.metadata?.translator == "甲")
        #expect(entry.metadata?.license == "CC BY 3.0")
        #expect(wiki.requestedQueries.count == 1)
    }
}

private nonisolated func blob(_ id: String, _ body: String) -> Data {
    let content = Data(body.utf8).base64EncodedString()
    return Data(
        """
        {"sha":"\(id)","encoding":"base64","content":"\(content)"}
        """.utf8)
}

private nonisolated func glossaryFixture(_ url: URL) async throws -> Data {
    switch url.lastPathComponent {
    case "HEAD":
        return Data(
            """
            {"sha":"tree","truncated":false,"tree":[{"type":"blob","path":"LICENSE.md","sha":"notice"}]}
            """.utf8)
    case "notice":
        return blob(
            "notice",
            "All prose content is available under\n([CC-BY-SA 2.5](https://creativecommons.org/licenses/by-sa/2.5/))"
        )
    case "glossary" where url.query == "ref=tree":
        return Data(
            """
            [{"path":"files/zh-cn/glossary/test","sha":"dir","type":"dir"}]
            """.utf8)
    case "index.md" where url.query == "ref=tree":
        let markdown = """
            ---
            title: 测试
            slug: Glossary/Test
            l10n:
              sourceCommit: 0123456789012345678901234567890123456789
            ---
            测试用于验证行为。
            """
        let body = Data(markdown.utf8).base64EncodedString()
        return Data(
            """
            {"path":"files/zh-cn/glossary/test/index.md","encoding":"base64","content":"\(body)"}
            """.utf8)
    default:
        throw URLError(.badURL)
    }
}
