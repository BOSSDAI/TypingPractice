import Foundation
import Synchronization
import Testing

@testable import TypingPractice

@MainActor
struct GitHubPassageSearchTests {
    @Test("Expiry during discovery prevents the next download")
    func expireDuringDiscovery() async throws {
        let requests = Mutex<[String]>([])
        let deadline = PassageSearchDeadline(
            hasExpired: { requests.withLock { $0.count >= 2 } },
            waitUntilExpiry: { try await Task.sleep(for: .seconds(60)) })
        var search = GitHubPassageSearch { url in
            requests.withLock { $0.append(url.lastPathComponent) }
            return try await glossaryFixture(url)
        }
        let length = try #require(PassageLengthSelection(upperBound: 50))
        var remainingRequests = 8

        await #expect(throws: URLError(.timedOut)) {
            try await search.findNextPassage(
                in: .encyclopedia, length: length, excluding: [],
                remainingRequests: &remainingRequests, deadline: deadline)
        }

        #expect(requests.withLock { $0 } == ["HEAD", "notice"])
    }

    @Test("A timeout interrupts an active download and keeps that candidate available for retry")
    func retryTimedOutCandidate() async throws {
        let attempts = Mutex(0)
        let deadline = PassageSearchDeadline(
            hasExpired: { false },
            waitUntilExpiry: {
                while attempts.withLock({ $0 }) == 0 {
                    try Task.checkCancellation()
                    await Task.yield()
                }
            })
        var search = GitHubPassageSearch { url in
            if url.lastPathComponent == "index.md" {
                let attempt = attempts.withLock { count in
                    count += 1
                    return count
                }
                if attempt == 1 {
                    try await Task.sleep(for: .seconds(60))
                    Issue.record("The deadline did not cancel the download")
                }
            }
            return try await glossaryFixture(url)
        }
        let length = try #require(PassageLengthSelection(upperBound: 50))
        var remainingRequests = 8

        await #expect(throws: URLError(.timedOut)) {
            try await search.findNextPassage(
                in: .encyclopedia, length: length, excluding: [],
                remainingRequests: &remainingRequests, deadline: deadline)
        }
        let result = try await search.findNextPassage(
            in: .encyclopedia, length: length, excluding: [],
            remainingRequests: &remainingRequests, deadline: .after(.seconds(12)))

        #expect(result?.text == "测试用于验证行为。")
        #expect(remainingRequests == 3)
    }

    @Test(
        "Prefer a new author when the budget permits, keeping the first match if a later read fails",
        arguments: [(4, false, "甲"), (5, false, "乙"), (5, true, "甲")])
    func rotateAuthors(requestLimit: Int, failSecond: Bool, expectedAuthor: String) async throws {
        let wiki = MediaWikiClientStub()
        wiki.responseHandler = { _, _ in throw URLError(.timedOut) }
        let downloads = Mutex<[String]>([])
        let backupSearch = GitHubPassageSearch { url in
            let file = url.lastPathComponent
            downloads.withLock { $0.append(file) }
            if file == "second" && failSecond { throw URLError(.timedOut) }
            return try translatedProseFixture(file)
        }
        var provider = OnlinePassageProvider(
            client: wiki, roots: [.foreignProse: [.category("散文")]],
            requestLimit: requestLimit, backupSearch: backupSearch)
        let length = try #require(PassageLengthSelection(upperBound: 50))
        let exclusions = PassageExclusions(
            currentText: "旧作。", recent: [PassageFingerprint("旧作。", author: "甲")])

        let result = try await provider.findPassage(
            preferredCategories: [.foreignProse], length: length, excluding: exclusions)

        guard case .found(let passage) = result else {
            Issue.record("Expected a translated work")
            return
        }
        #expect(passage.metadata?.author == expectedAuthor)
        #expect(downloads.withLock { $0.count } + wiki.requestedQueries.count == requestLimit)
    }

    @Test("Wikipedia alone can fail over to a versioned Chinese definition")
    func switchEncyclopedia() async throws {
        let wiki = MediaWikiClientStub()
        wiki.responseHandler = { _, _ in throw URLError(.timedOut) }
        var provider = OnlinePassageProvider(
            client: wiki, backupSearch: GitHubPassageSearch(download: glossaryFixture))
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
        let wiki = MediaWikiClientStub()
        wiki.responseHandler = { _, _ in throw URLError(.timedOut) }
        let backupSearch = GitHubPassageSearch { url in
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
        var provider = OnlinePassageProvider(client: wiki, backupSearch: backupSearch)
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

// The prose title hint puts the recent author first regardless of the shuffled directory.
private nonisolated func translatedProseFixture(_ file: String) throws -> Data {
    switch file {
    case "HEAD":
        return Data(
            """
            {"sha":"root","truncated":false,"tree":[
            {"type":"blob","path":"zh/1234_行程.md","sha":"second","size":240},
            {"type":"blob","path":"zh/4567_我的旅行.md","sha":"first","size":240},
            {"type":"blob","path":"zh/README.md","sha":"index"}]}
            """.utf8)
    case "index":
        return blob(
            file,
            """
            1234 | 行程 | HTML | [CC-BY](https://creativecommons.org/licenses/by/3.0/)
            4567 | 我的旅行 | HTML | [CC-BY](https://creativecommons.org/licenses/by/3.0/)
            """)
    case "first", "second":
        let (title, author, body) =
            file == "first" ? ("我的旅行", "甲", "我在海边长大。") : ("行程", "乙", "我在山谷长大。")
        return blob(
            file,
            """
            # \(title)
            ##
            \(body)
            ##
            * License: [CC-BY]
            * Text: \(author)
            * Translation: 丙
            * Language: zh
            """)
    default:
        throw URLError(.badURL)
    }
}
