import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct WikisourcePassageProviderTests {
    @Test("A reviewed Wikisource revision supplies only its body and retains its source on retry")
    func loadReviewedWork() async throws {
        let provider = try makeProvider()
        let result = try await provider.fetchPassage(in: .classicalProse)
        let passage = try #require(result)
        let metadata = try #require(passage.metadata)

        #expect(passage.text == "山不在高，有仙则名。\n水不在深，有龙则灵。")
        #expect(passage.wasConvertedToSimplifiedChinese)
        #expect(passage.category == .classicalProse)
        #expect(!passage.isExcerpt)
        #expect(metadata.title == "陋室銘")
        #expect(metadata.author == "劉禹錫")
        #expect(
            metadata.url.absoluteString == "https://zh.wikisource.org/w/index.php?oldid=14221006")
        #expect(!metadata.license.isEmpty)

        let session = PracticeSession(passage: passage)
        #expect(session.passage == passage)
        #expect(!session.isRunning)
        session.updateCommittedText("山")
        session.restartAttempt()
        #expect(session.passage == passage)
        #expect(session.committedText.isEmpty)
    }

    @Test("Unsupported categories do not contact Wikisource")
    func skipUnsupportedCategory() async throws {
        let client = MockWikisourceClient(result: .failure(URLError(.badURL)))
        let provider = WikisourcePassageProvider(wikisourceClient: client)

        let passage = try await provider.fetchPassage(in: .dailyConversation)
        #expect(passage == nil)
        #expect(client.requestedRevisionIDs.isEmpty)
    }

    @Test("Only reviewed wikitext with an unambiguous copyright notice is eligible")
    func skipUnreviewedWork() async throws {
        let providers = try [
            makeProvider(revisionID: 14221007),
            makeProvider(title: "另一篇文章"),
            makeProvider(contentModel: "json"),
            makeProvider(copyrightTemplate: ""),
            makeProvider(copyrightTemplate: "{{版權不明}}"),
            makeProvider(copyrightTemplate: "{{唐朝作品}}\n{{版權不明}}"),
            makeProvider(body: " \n\t"),
        ]
        for provider in providers {
            let passage = try await provider.fetchPassage(in: .classicalProse)
            #expect(passage == nil)
        }
    }

    /// - Parameter body: Text with extra tags that make the practice boundaries ambiguous.
    @Test(
        "Ambiguous body boundaries are retrieval failures",
        arguments: ["一。</onlyinclude><onlyinclude>二。", "一。</onlyinclude>二。"])
    func rejectAmbiguousBody(_ body: String) async throws {
        let provider = try makeProvider(body: body)

        await #expect(throws: URLError(.cannotParseResponse)) {
            try await provider.fetchPassage(in: .classicalProse)
        }
    }

    @Test("Network failures reach the caller for retry")
    func reportNetworkFailure() async {
        let client = MockWikisourceClient(result: .failure(URLError(.notConnectedToInternet)))
        let provider = WikisourcePassageProvider(wikisourceClient: client)

        await #expect(throws: URLError(.notConnectedToInternet)) {
            try await provider.fetchPassage(in: .classicalProse)
        }
        #expect(client.requestedRevisionIDs == [14221006])
    }

    @Test("Editorial notes are removed before measuring the simplified text")
    func cleanPracticeBody() async throws {
        let body = """
            風起。<ref name="note">編者說明
            第二行。</ref><!-- 頁碼 --><br/>雲散了。<ref name="note" />
            <references />
            """
        let provider = try makeProvider(body: body)
        let passage = try await provider.fetchPassage(in: .classicalProse)

        #expect(passage?.text == "风起。\n云散了。")
        #expect(passage?.characterCount == 8)
        #expect(passage?.isExcerpt == false)
    }

    /// - Parameter body: Unresolved markup that must never reach the practice window.
    @Test("Unsupported markup is skipped", arguments: ["文<ref>注", "{{导航}}", "[[File:图.jpg]]"])
    func rejectUnresolvedMarkup(_ body: String) async throws {
        let provider = try makeProvider(body: body)
        let passage = try await provider.fetchPassage(in: .classicalProse)
        #expect(passage == nil)
    }

    @Test("A source containing only editorial notes has no practice body")
    func rejectNotesOnly() async throws {
        let provider = try makeProvider(body: "<!-- 頁碼 -->\n<ref>注釋</ref><br>　")
        let passage = try await provider.fetchPassage(in: .classicalProse)
        #expect(passage == nil)
    }

    // MARK: - Test Revisions

    /// Builds a revision using the reviewed layout so tests can vary one field at a time.
    ///
    /// - Parameter revisionID: The revision ID returned by the mock client.
    /// - Parameter title: The page title used to verify the work's identity.
    /// - Parameter contentModel: The format MediaWiki reports for the page source.
    /// - Parameter body: The text placed between the `onlyinclude` tags.
    /// - Parameter copyrightTemplate: The footer checked against the reviewed copyright notice.
    /// - Returns: A provider whose mock client supplies the specified page revision.
    private func makeProvider(
        revisionID: Int = 14221006, title: String = "陋室銘", contentModel: String = "wikitext",
        body: String = "山不在高，有仙則名。\n\n水不在深，有龍則靈。", copyrightTemplate: String = "{{唐朝作品}}"
    ) throws -> WikisourcePassageProvider {
        let wikitext = """
            {{Header|title=\(title)|author=劉禹錫}}
            <onlyinclude>
            \(body)
            </onlyinclude>
            \(copyrightTemplate)
            """
        let permalink = try #require(
            URL(string: "https://zh.wikisource.org/w/index.php?oldid=\(revisionID)"))
        let pageRevision = WikisourcePageRevision(
            id: revisionID, title: title, contentModel: contentModel, source: wikitext,
            permalink: permalink)
        let client = MockWikisourceClient(result: .success(pageRevision))
        return WikisourcePassageProvider(wikisourceClient: client)
    }
}

@MainActor
private final class MockWikisourceClient: WikisourceClient {
    private(set) var requestedRevisionIDs: [Int] = []
    private let result: Result<WikisourcePageRevision, URLError>

    /// Configures the response shared by all requests to this mock.
    ///
    /// - Parameter result: The page revision to return or the URL error to throw.
    init(result: Result<WikisourcePageRevision, URLError>) {
        self.result = result
    }

    /// Records every requested revision ID, including requests that fail.
    ///
    /// - Parameter id: The revision ID requested by the provider.
    /// - Returns: The configured revision on success.
    /// - Throws: The configured URL error on failure.
    func fetchPageRevision(id: Int) async throws -> WikisourcePageRevision {
        requestedRevisionIDs.append(id)
        return try result.get()
    }
}
