import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct RecentSelectionTests {
    @Test("Prefer unseen work, then relax history oldest first without repeating the current text",
        arguments: [(true, "新。"), (false, "旧。")])
    func preferNewWork(includeNew: Bool, expected: String) async throws {
        let client = CatalogStub()
        let previous = [
            makeProseRevision("甲", "近。"), makeProseRevision("乙", "舊。"),
            makeProseRevision("丙", "當前。"),
        ]
        let pages = includeNew ? previous + [makeProseRevision("丁", "新。")] : previous
        client.responseHandler = { _, _ in WikiBatch(pages: pages) }
        var provider = WikiPassageProvider(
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

    @Test("A new work on a later page outranks the first page's recent match")
    func keepLookingPastRecentMatch() async throws {
        let client = CatalogStub()
        client.responseHandler = { _, cursor in
            if cursor.continuationParameters.isEmpty {
                return WikiBatch(
                    pages: [makeProseRevision("甲", "近。")],
                    continuationParameters: ["gcmcontinue": "next"])
            }
            return WikiBatch(pages: [makeProseRevision("乙", "新。")])
        }
        var provider = WikiPassageProvider(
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
