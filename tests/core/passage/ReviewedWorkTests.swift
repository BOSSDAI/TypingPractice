import CryptoKit
import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct ReviewedWorkTests {
    @Test("Fixed lines include blank lines in their offsets and protect the entire source")
    func verifyLines() throws {
        let source = "題名\n\n東風\n西雨\n版權"
        let work = makeWork(source: source, lines: 3...4, count: 5)
        let url = try #require(URL(string: "https://example.org/1"))
        let passage = try #require(try work.makePassage(from: source, sourceURL: url))
        #expect(passage.text == "东风\n西雨")
        #expect(passage.metadata?.licenseURL != nil)
        #expect(try work.makePassage(from: source + "?", sourceURL: url) == nil)
        #expect(
            try work.makePassage(
                from: source.replacingOccurrences(of: "風", with: "雪"), sourceURL: url) == nil)
        for invalid in [
            makeWork(source: source, lines: 0...4, count: 5),
            makeWork(source: source, lines: 3...6, count: 5),
            makeWork(source: source, lines: 3...4, count: 4),
        ] {
            #expect(try invalid.makePassage(from: source, sourceURL: url) == nil)
        }
    }

    @Test("Whole poems outside the requested interval need no download")
    func skipLongPoem() throws {
        let length = try #require(PassageLengthSelection(upperBound: 50))
        let poem = makeWork(source: String(repeating: "山", count: 51), lines: 1...1, count: 51)
        #expect(!poem.canMatch(length))
    }

    private func makeWork(source: String, lines: ClosedRange<Int>, count: Int) -> WikisourceWork {
        let hash = SHA256.hash(data: Data(source.utf8)).map { String(format: "%02x", $0) }.joined()
        return WikisourceWork(
            revisionID: 1, title: "題名", author: "作者", category: .classicalPoetry,
            body: .lines(lines, characterCount: count, sha256: hash),
            publicDomainBasis: "公有领域", attribution: "测试")
    }
}
