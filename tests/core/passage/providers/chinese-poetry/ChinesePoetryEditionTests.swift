import Foundation
import Testing

@testable import TypingPractice

struct ChinesePoetryEditionTests {
    @Test("A poem keeps its lines and the volume's credits without editorial notes")
    func readWholePoem() async throws {
        let json = """
            [{"volume":"卷一","title":"小詩","author":"詩人","notes":["編者注"],
              "paragraphs":["風起。","雲散。"]}]
            """
        let volume = try await volumeReference(for: .classicalPoetry)
        let edition = ChinesePoetryEdition(volume: volume, volumeData: Data(json.utf8))
        let length = try #require(PassageLengthSelection(upperBound: 50))

        let match = try await edition.selectPassage(for: length, excluding: [])

        #expect(match?.text == "风起。\n云散。")
        #expect(match?.metadata?.author == "詩人")
        #expect(match?.metadata?.title == "小詩")
        #expect(match?.metadata?.url == volume.sourceURL)
        #expect(match?.metadata?.licenseURL == volume.licenseURL)
        #expect(match?.isExcerpt == false)
    }

    @Test(
        "An uncredited, annotated or translated record is skipped",
        arguments: [
            (PassageCategory.classicalPoetry, #"{"title":"詩","volume":"卷一","paragraphs":["山。"]}"#),
            (.classicalPoetry, #"{"title":"詩","volume":"卷一","author":"甲","paragraphs":["山[一]。"]}"#),
            (
                .classicalPoetry,
                #"{"title":"詩","volume":"卷一","author":"甲","translator":"乙","paragraphs":["山。"]}"#
            ),
            (.classicalProse, #"{"chapter":"篇","translation":"白話","paragraphs":["山。"]}"#),
            (.classicalProse, #"{"chapter":"篇","paragraphs":["山（注）。"]}"#),
        ])
    func rejectAmbiguousRecord(category: PassageCategory, record: String) async throws {
        let volume = try await volumeReference(for: category)
        let edition = ChinesePoetryEdition(volume: volume, volumeData: Data(record.utf8))
        let length = try #require(PassageLengthSelection(upperBound: 50))

        let match = try await edition.selectPassage(for: length, excluding: [])

        #expect(match == nil)
    }

    @Test("A single chapter can be searched again with different exclusions")
    func reuseDownloadedChapter() async throws {
        let volume = try await volumeReference(for: .classicalProse)
        let json = #"{"chapter":"山水","paragraphs":["風起。"]}"#
        let edition = ChinesePoetryEdition(volume: volume, volumeData: Data(json.utf8))
        let length = try #require(PassageLengthSelection(upperBound: 50))

        let first = try await edition.selectPassage(for: length, excluding: [])
        let repeated = try await edition.selectPassage(for: length, excluding: ["风起。"])

        #expect(first?.text == "风起。")
        #expect(repeated == nil)
    }

    @Test("Long excerpts never cross chapters", arguments: [2_950, 3_000])
    func selectOneChapter(_ count: Int) async throws {
        let paragraph = String(repeating: "山", count: count - 1) + "。"
        let json = """
            [{"chapter":"甲","paragraphs":["\(paragraph)"]},{"chapter":"乙","paragraphs":["「水。」"]}]
            """
        let volume = try await volumeReference(for: .classicalProse)
        let edition = ChinesePoetryEdition(volume: volume, volumeData: Data(json.utf8))
        let length = try #require(PassageLengthSelection(upperBound: 3_000))

        let match = try await edition.selectPassage(for: length, excluding: [])

        #expect(match?.text == (count == 3_000 ? paragraph : nil))
    }

    private func volumeReference(for category: PassageCategory) async throws
        -> ChinesePoetrySource.VolumeReference
    {
        let volumes = try await ChinesePoetrySource.discoverVolumes(using: chinesePoetryFixture())
        return try #require(volumes.first { $0.category == category })
    }
}
