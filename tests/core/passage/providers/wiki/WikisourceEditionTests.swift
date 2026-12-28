import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct WikisourceEditionTests {
    // MARK: - Poems and Quotations

    @Test("A poem keeps its line breaks and uses the first reading of each variant")
    func keepWholePoemAndBaseReading() throws {
        let page = WikiRevision(
            site: .wikisource, title: "天淨沙·秋思", id: 1_491_130,
            source: """
                {{header|author=馬致遠|type=元曲|notes={{Textquality|75%}}}}
                <onlyinclude><poem>
                枯藤、老樹、昏鴉。
                小橋、流水、{{另|人家|平沙}}。
                古道、西風、瘦馬。
                夕陽西下，斷腸人在天涯。
                </poem></onlyinclude>{{元朝作品}}[[Category:全元曲]]
                """)

        let poem = try #require(WikisourceEdition(page)?.makePassage(in: .classicalPoetry))

        #expect(poem.text == "枯藤、老树、昏鸦。\n小桥、流水、人家。\n古道、西风、瘦马。\n夕阳西下，断肠人在天涯。")
        #expect(!poem.isExcerpt)

        let longer = try #require(PassageLengthSelection(upperBound: 100))

        #expect(poem.selectPassage(for: longer) == nil)
    }

    @Test("A quotation keeps the speaker and the complete utterance together")
    func quotationRequiresBoundariesAndRetainsCredit() throws {
        let page = makeProseRevision("山水記", "風起。先生曰：「雨將至。歸乎？」天晴。")
        let edition = try #require(WikisourceEdition(page))
        let length = try #require(PassageLengthSelection(upperBound: 50))

        let match = try #require(edition.selectPassage(in: .quotation, length: length, excluding: []))

        #expect(match.text == "先生曰：“雨将至。归乎？”")
        #expect(match.metadata?.url == page.permalink)
        #expect(match.isExcerpt)
        #expect(edition.selectPassage(in: .quotation, length: length, excluding: [match.text]) == nil)

        let long = makeProseRevision("山水記", "先生曰：「雨將至。" + String(repeating: "風", count: 52) + "。」")

        #expect(
            WikisourceEdition(long)?.selectPassage(in: .quotation, length: length, excluding: []) == nil)
    }

    @Test(
        "Incomplete or unattributed quotations are skipped",
        arguments: ["先生曰：「未完。", "先生曰：「未完」", "「不知出處。」", "甲曰：「乙。”“丙。”"])
    func rejectUnclearQuotes(_ text: String) {
        #expect(text.quotations.isEmpty)
    }

    // MARK: - Translations and Linked Chapters

    @Test(
        "A translation requires valid notices for both the original and the translation",
        arguments: [
            "{{PD-old}}", "{{translation license|original={{PD-old}}}}",
            "{{translation license|original={{PD-old}}|translation={{Not-PD-US-old|1966|1943}}}}",
            "{{translation license|original={{PD-old}}|translation={{Pd/1996|2004}}}}",
            "{{translation license|original={{unknown}}|translation={{PD-old}}}}",
        ])
    func requireBothNotices(_ license: String) {
        #expect(WikisourceEdition(translated("新作", license: license)) == nil)
    }

    @Test("A translation on the next page becomes ineligible when its license changes")
    func nextPageAndChangedTranslation() async throws {
        let title = UUID().uuidString
        defer { UserDefaults.standard.removePersistentDomain(forName: title) }
        let client = MediaWikiClientStub()
        var eligible = true
        client.responseHandler = { _, cursor in
            if cursor == WikiCursor() {
                return WikiBatch(
                    pages: [translated("甲")], continuationParameters: ["gsroffset": "12"])
            }
            let page =
                eligible ? translated(title) : translated(title, license: "{{PD-old}}", id: 43)
            return WikiBatch(pages: [page])
        }
        let picker = OnlinePassagePicker(
            currentPassageText: "", userDefaults: UserDefaults(suiteName: title)!,
            provider: OnlinePassageProvider(
                client: client, roots: [.foreignFiction: [.search("小說")]], randomStart: false)
        )

        picker.selectLength(50)
        await picker.loadPreview()

        #expect(picker.previewPassage?.metadata?.title == "甲")

        picker.requestAnotherPassage()
        await picker.loadPreview()

        let passage = try #require(picker.previewPassage)
        #expect(passage.metadata?.title == title)
        #expect(passage.metadata?.translator == "乙、丙")
        #expect(passage.metadata?.url == translated(title).permalink)

        let session = PracticeSession(passage: passage)
        session.updateCommittedText(String(passage.text.prefix(1)))
        eligible = false

        picker.selectLength(100)
        picker.selectLength(50)
        await picker.loadPreview()
        picker.requestAnotherPassage()
        await picker.loadPreview()
        session.restartAttempt()

        #expect(session.passage == passage)
        #expect(picker.searchState == .exhausted)
        #expect(picker.previewPassage?.metadata?.title == "甲")
    }

    @Test("A linked chapter retains both the chapter and edition URLs")
    func followLinkedChaptersOnlyAndKeepBothRevisions() async throws {
        let parent = WikiRevision(
            site: .wikisource, title: "某書", id: 71,
            source: """
                {{Header|author=作者|type=明朝小說}}
                * [[某書/第一回|一]]
                * [[/第一回|一]]
                * [[他書/第二回|二]]
                {{明朝作品}}
                """)

        let edition = try #require(WikisourceEdition(parent))

        #expect(edition.chapters == ["某書/第一回"])

        let chapter = WikiRevision(
            site: .wikisource, title: "某書/第一回", id: 72,
            source: "{{Novel|某書|第一回}}山中有泉。{{Novel-f||}}")
        let client = MediaWikiClientStub()
        client.responseHandler = { query, _ in
            if case .titles = query { return WikiBatch(pages: [parent, chapter]) }
            return WikiBatch(pages: [parent, parent, chapter])
        }
        var provider = OnlinePassageProvider(
            client: client, roots: [.chineseFiction: [.category("明朝小說")]])

        let result = try await provider.findPassage(
            preferredCategories: [], length: #require(PassageLengthSelection(upperBound: 50)),
            excluding: [])

        guard case .found(let match) = result else {
            Issue.record("Missing chapter")
            return
        }
        #expect(match.metadata?.url == chapter.permalink)
        #expect(match.metadata?.editionURL == parent.permalink)
        #expect(match.isExcerpt)
        #expect(client.requestedQueries == [.category("明朝小說"), .titles(["某書", "某書/第一回"])])
    }

    // MARK: - Header Credits

    @Test(
        "Missing or ambiguous author and translator credits exclude the edition",
        arguments: [
            "author=不詳", "author=甲|author=乙", "author=甲|translator=[[乙]]",
            "author=甲|譯者=乙", "notes={{test|author=乙}}",
        ])
    func rejectAmbiguousCredits(_ fields: String) {
        let page = WikiRevision(
            site: .wikisource, title: "新作", id: 72,
            source: "{{Header|\(fields)}}<onlyinclude>正文。</onlyinclude>{{PD-old}}")

        #expect(WikisourceEdition(page) == nil)
    }

    @Test("A quality tag before the header preserves the author credit")
    func handleQualityTagsBeforeHeader() throws {
        let page = WikiRevision(
            site: .wikisource, title: "春遊記", id: 72,
            source:
                "{{Textquality|50%}}{{Header|author=作者|notes={{note|author=旁人}}}}<onlyinclude>春遊。</onlyinclude>{{PD-old}}"
        )

        let edition = try #require(WikisourceEdition(page))

        #expect(edition.author == "作者")
    }
}

private func translated(
    _ title: String,
    license: String = "{{translation license|original={{PD-old}}|translation={{Pd/1923|1926}}}}",
    id: Int = 42
) -> WikiRevision {
    WikiRevision(
        site: .wikisource, title: title, id: id,
        source: """
            {{Header|author=甲|translator=乙|translator2=丙|type=小說}}
            \(title)。
            \(license)
            """)
}
