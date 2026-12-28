import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct RecentSelectionTests {
    @Test(
        "Prefer unseen work, then relax history oldest first without repeating the current text",
        arguments: [(true, "新。"), (false, "旧。")])
    func preferNewWork(includeNew: Bool, expected: String) async throws {
        let client = MediaWikiClientStub()
        let previous = [
            makeProseRevision("甲", "近。"), makeProseRevision("乙", "舊。"),
            makeProseRevision("丙", "當前。"),
        ]
        let pages = includeNew ? previous + [makeProseRevision("丁", "新。")] : previous
        client.responseHandler = { _, _ in WikiBatch(pages: pages) }
        var provider = OnlinePassageProvider(
            client: client, roots: [.classicalProse: [.category("文")]], requestLimit: 1)
        let length = try #require(PassageLengthSelection(upperBound: 50))
        let exclusions = PassageExclusions(
            currentText: "当前。", recent: ["近。", "旧。", "当前。"].map { PassageFingerprint($0) })

        let result = try await provider.findPassage(
            preferredCategories: [], length: length, excluding: exclusions)

        guard case .found(let match) = result else {
            Issue.record("Missing eligible selection")
            return
        }
        #expect(match.text == expected)
    }

    @Test(
        "Rotate authors after both a preview and a confirmed selection", arguments: [true, false])
    func preferAnotherAuthor(preview: Bool) async throws {
        let client = MediaWikiClientStub()
        client.responseHandler = { _, _ in
            WikiBatch(pages: [
                makeProseRevision("甲", "春。"), makeProseRevision("乙", "夏。", author: "李四"),
            ])
        }
        var provider = OnlinePassageProvider(
            client: client, roots: [.classicalProse: [.category("文")]], requestLimit: 1)
        let length = try #require(PassageLengthSelection(upperBound: 50))
        let previous = PassageFingerprint("冬。", author: "张三")
        var exclusions = PassageExclusions(currentText: "", recent: preview ? [] : [previous])
        if preview {
            exclusions.markAsShown(previous)
        }

        let result = try await provider.findPassage(
            preferredCategories: [], length: length, excluding: exclusions)

        guard case .found(let passage) = result else {
            Issue.record("Missing work by the other author")
            return
        }
        #expect(passage.metadata?.author == "李四")
    }

    @Test(
        "Prefer a different work but keep another excerpt when only one work fits",
        arguments: [true, false])
    func preferAnotherWork(includeOtherWork: Bool) async throws {
        let client = MediaWikiClientStub()
        let length = try #require(PassageLengthSelection(upperBound: 50))
        let first = String(repeating: "春", count: 30) + "。"
        let second = String(repeating: "秋", count: 29) + "。"
        let work = makeProseRevision("甲", first + second)
        let edition = try #require(WikisourceEdition(work))
        let previous = try #require(
            edition.selectPassage(in: .classicalProse, length: length, excluding: []))
        var exclusions: PassageExclusions = []
        exclusions.markAsShown(previous.fingerprint)
        client.responseHandler = { _, _ in
            WikiBatch(pages: includeOtherWork ? [work, makeProseRevision("乙", "冬。")] : [work])
        }
        var provider = OnlinePassageProvider(
            client: client, roots: [.classicalProse: [.category("文")]], requestLimit: 1)

        let result = try await provider.findPassage(
            preferredCategories: [], length: length, excluding: exclusions)

        guard case .found(let passage) = result else {
            Issue.record("Missing fresh excerpt")
            return
        }
        #expect(previous.text == first)
        #expect(passage.text == (includeOtherWork ? "冬。" : second))
    }

    @Test(
        "Try other selected categories before repeating an author within the request limit",
        arguments: [(1, "張三"), (2, "李四")])
    func rotateAcrossCategories(limit: Int, expectedAuthor: String) async throws {
        let client = MediaWikiClientStub()
        var isFirstRequest = true
        client.responseHandler = { _, _ in
            let author = isFirstRequest ? "張三" : "李四"
            isFirstRequest = false
            let page = makeProseRevision("甲", "先生曰：「雨將至。歸乎？」", author: author)
            return WikiBatch(pages: [page])
        }
        var provider = OnlinePassageProvider(
            client: client,
            roots: [.classicalProse: [.category("文")], .quotation: [.search("曰")]],
            requestLimit: limit)
        let length = try #require(PassageLengthSelection(upperBound: 50))
        let exclusions = PassageExclusions(
            currentText: "", recent: [PassageFingerprint("冬。", author: "張三")])

        let result = try await provider.findPassage(
            preferredCategories: [], length: length, excluding: exclusions)

        guard case .found(let passage) = result else {
            Issue.record("Missing eligible selection")
            return
        }
        #expect(passage.metadata?.author == expectedAuthor)
        #expect(client.requestedQueries.count == limit)
    }

    @Test("An unseen work can rank highest even when its author is unknown")
    func rankWorkWithoutAuthor() {
        var context = PassageSearchContext(remainingRequests: 1, exclusions: [])
        let passage = Passage(text: "春。")

        context.consider(passage)

        #expect(context.hasBestPossibleMatch)
        #expect(context.bestMatch == passage)
    }

    @Test("Existing history without author digests still excludes the current text")
    func readLegacyFingerprint() throws {
        let digest = PassageFingerprint("春。").digest.base64EncodedString()
        let data = Data(#"{"digest":"\#(digest)"}"#.utf8)

        let previous = try JSONDecoder().decode(PassageFingerprint.self, from: data)
        let exclusions = PassageExclusions(currentText: "春。", recent: [previous])

        #expect(previous.authorDigest == nil)
        #expect(exclusions.contains("春。"))
        #expect(exclusions.recentIndex(of: PassageFingerprint("春。", author: "張三")) == 0)
    }

    @Test("Saved excerpts and whole passages survive a history round trip")
    func preserveLegacyExcerptPositions() throws {
        let sourceDigest = PassageFingerprint("春夏秋冬春夏秋冬春夏秋冬").digest
        let source = sourceDigest.base64EncodedString()
        let excerpt = PassageFingerprint("春夏秋冬春夏秋冬春夏").digest.base64EncodedString()
        let whole = PassageFingerprint("冬。").digest.base64EncodedString()
        let history = """
            [
                {"digest":"\(excerpt)","position":{"source":"\(source)","range":[0,10]}},
                {"digest":"\(whole)"}
            ]
            """
        let overlapping = ExcerptPosition(sourceDigest: sourceDigest, range: 2..<12)
        let decoder = JSONDecoder()

        let loaded = try decoder.decode([PassageFingerprint].self, from: Data(history.utf8))
        let saved = try JSONEncoder().encode(loaded)
        let restored = try decoder.decode([PassageFingerprint].self, from: saved)

        let position = try #require(restored.first?.position)
        #expect(position.sourceDigest == sourceDigest)
        #expect(position.range == 0..<10)
        #expect(position.overlapsMost(of: overlapping))
        #expect(restored.count == 2)
        #expect(restored.last == PassageFingerprint("冬。"))
    }

    @Test("A new work on a later page outranks the first page's recent match")
    func keepLookingPastRecentMatch() async throws {
        let client = MediaWikiClientStub()
        client.responseHandler = { _, cursor in
            if cursor.continuationParameters.isEmpty {
                return WikiBatch(
                    pages: [makeProseRevision("甲", "近。")],
                    continuationParameters: ["gcmcontinue": "next"])
            }
            return WikiBatch(pages: [makeProseRevision("乙", "新。")])
        }
        var provider = OnlinePassageProvider(
            client: client, roots: [.classicalProse: [.category("文")]], requestLimit: 2)
        let length = try #require(PassageLengthSelection(upperBound: 50))
        let exclusions = PassageExclusions(currentText: "", recent: [PassageFingerprint("近。")])

        let result = try await provider.findPassage(
            preferredCategories: [], length: length, excluding: exclusions)

        guard case .found(let match) = result else {
            Issue.record("Missing second page")
            return
        }
        #expect(match.text == "新。")
    }
}
