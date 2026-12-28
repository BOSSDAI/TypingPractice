import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct PassageSelectionTests {
    @Test("The first two intervals meet exactly at 50 and 51 characters")
    func checkAdjacentIntervals() throws {
        let first = try #require(PassageLengthSelection(upperBound: 50))
        let second = try #require(PassageLengthSelection(upperBound: 100))
        let fifty = try makePassage(sentence(50))
        let fiftyOne = try makePassage(sentence(51))

        #expect(fifty.selectPassage(for: first) == fifty)
        #expect(fifty.selectPassage(for: second) == nil)
        #expect(fiftyOne.selectPassage(for: first) == nil)
        #expect(fiftyOne.selectPassage(for: second) == fiftyOne)
    }

    @Test("Poems stay whole, including their line breaks, even when a single line would fit")
    func preservePoems() throws {
        let first = try #require(PassageLengthSelection(upperBound: 50))
        let second = try #require(PassageLengthSelection(upperBound: 100))
        let short = try makePassage("山静。\n水清。", category: .classicalPoetry)
        let long = try makePassage(sentence(30) + "\n" + sentence(30), category: .classicalPoetry)
        let fragment = try makePassage("水清。", category: .classicalPoetry, isExcerpt: true)

        #expect(short.selectPassage(for: first) == short)
        #expect(short.selectPassage(for: first, excluding: [short.text]) == nil)
        #expect(short.selectPassage(for: second) == nil)
        #expect(long.selectPassage(for: first) == nil)
        #expect(long.selectPassage(for: second) == long)
        #expect(fragment.selectPassage(for: first) == nil)
    }

    @Test("Excluding a full work still allows a shorter span with the same opening")
    func selectEarlierEnding() throws {
        let length = try #require(PassageLengthSelection(upperBound: 50))
        let first = sentence(30)
        let last = sentence(17)
        let source = try makePassage(first + last)

        let excerpt = try #require(source.selectPassage(for: length, excluding: [source.text]))

        #expect(excerpt.text == first)
        #expect(excerpt.isExcerpt)
        #expect(source.selectPassage(for: length, excluding: [source.text, first, last]) == nil)
    }

    @Test("Moving by one short sentence does not count as a new excerpt")
    func skipOverlappingExcerpts() throws {
        let length = try #require(PassageLengthSelection(upperBound: 100))
        let text = "山。" + sentence(97) + "水。"
        let source = try makePassage(text)
        let first = try #require(source.selectPassage(for: length))
        var exclusions: PassageExclusions = []
        exclusions.markAsShown(first.fingerprint)

        let second = source.selectPassage(for: length, excluding: exclusions)

        #expect(first.excerptPosition?.range.count == 99)
        #expect(second == nil)
    }

    @Test("A complete paragraph outranks a longer sentence from another paragraph")
    func preferWholeParagraph() throws {
        let length = try #require(PassageLengthSelection(upperBound: 50))
        let paragraph = "  風停了，雨也停了。"
        let source = try makePassage(sentence(48) + sentence(18) + "\r\n \t\n" + paragraph)

        let selection = try #require(source.selectPassage(for: length))

        #expect(selection.text == "  风停了，雨也停了。")
        #expect(selection.metadata == source.metadata)
        #expect(selection.category == source.category)
        #expect(selection.isExcerpt)
        #expect(selection.wasConvertedToSimplifiedChinese)
    }

    @Test("Paragraph separators count once in the preview and in the practice session")
    func countParagraphBreaks() throws {
        let length = try #require(PassageLengthSelection(upperBound: 50))
        let first = sentence(24)
        let second = sentence(25)
        let source = try makePassage(first + "\r\n　\n\n" + second + "\n" + sentence(51))

        let selection = try #require(source.selectPassage(for: length))

        #expect(selection.text == first + "\n" + second)
        #expect(selection.characterCount == 50)

        let session = PracticeSession(passage: selection)

        session.updateCommittedText(selection.text)

        #expect(session.isCompleted)
        #expect(session.correctCharacterCount == 50)
    }

    @Test("Sentences can span paragraphs without including an oversized neighbor")
    func crossParagraphBoundary() throws {
        let length = try #require(PassageLengthSelection(upperBound: 100))
        let source = try makePassage(
            sentence(110) + sentence(45) + "\n" + sentence(54) + sentence(130))

        let selection = try #require(source.selectPassage(for: length))

        #expect(selection.text == sentence(45) + "\n" + sentence(54))
        #expect(selection.characterCount == 100)
    }

    @Test("A sentence too long for the interval is skipped without cutting through it")
    func skipOversizedSentence() throws {
        let length = try #require(PassageLengthSelection(upperBound: 500))
        let source = try makePassage(sentence(650) + sentence(225) + sentence(274) + sentence(30))

        let selection = try #require(source.selectPassage(for: length))

        #expect(selection.text == sentence(225) + sentence(274))
        #expect(selection.characterCount == 499)

        let oversized = try makePassage(sentence(501))

        #expect(oversized.selectPassage(for: length) == nil)
    }

    @Test("Closing marks count toward the upper bound and stay with their sentence")
    func keepClosingQuotes() throws {
        let length = try #require(PassageLengthSelection(upperBound: 50))
        let quote = "“「" + String(repeating: "好", count: 44) + "！？」”"
        let fitting = try makePassage(quote + sentence(60))
        let overflowing = try makePassage("他" + quote + "走了。")

        let expected = "“‘" + String(repeating: "好", count: 44) + "！？’”"

        #expect(fitting.selectPassage(for: length)?.text == expected)
        #expect(overflowing.selectPassage(for: length)?.text == "走了。")
    }

    @Test("A multi-sentence quotation cannot be split in the middle")
    func preserveQuotedSpeech() throws {
        let length = try #require(PassageLengthSelection(upperBound: 50))
        let quote = "“" + sentence(40) + sentence(20) + "”"
        let source = try makePassage(quote + "雨停了。")

        #expect(source.selectPassage(for: length)?.text == "雨停了。")
    }

    @Test("A decimal point does not break an oversized sentence")
    func preserveDecimalNumbers() throws {
        let length = try #require(PassageLengthSelection(upperBound: 50))
        let source = try makePassage(String(repeating: "甲", count: 42) + "3.14" + sentence(9))

        #expect(source.selectPassage(for: length) == nil)
    }

    @Test("The final interval counts extended grapheme clusters and never exceeds 3,000")
    func selectMaximumLength() throws {
        let length = try #require(PassageLengthSelection(upperBound: 3_000))
        let expected = String(repeating: "👩‍💻", count: 2_999) + "。"
        let source = try makePassage(expected + "再见。")

        let selection = try #require(source.selectPassage(for: length))

        #expect(selection.text == expected)
        #expect(selection.characterCount == 3_000)
        #expect(source.characterCount == 3_003)
    }

    @Test("A straight opening quote after a sentence belongs to the next sentence")
    func keepStraightOpeningQuote() throws {
        let length = try #require(PassageLengthSelection(upperBound: 50))
        let first = sentence(50)
        let source = try makePassage(first + "\"" + sentence(55) + "\"")

        #expect(source.selectPassage(for: length)?.text == first)
    }

    @Test("A line break inside quoted speech cannot leave a dangling quote")
    func keepMultilineQuotation() throws {
        let length = try #require(PassageLengthSelection(upperBound: 50))
        let quotation = "“" + sentence(30) + "\n" + sentence(30) + "”"
        let source = try makePassage(quotation + "\n雨停了。")

        #expect(source.selectPassage(for: length)?.text == "雨停了。")
    }

    @Test("Ties select one of the longest complete spans, never a shorter one")
    func selectAmongTies() throws {
        let length = try #require(PassageLengthSelection(upperBound: 50))
        let first = "甲" + sentence(48)
        let second = "乙" + sentence(48)
        let source = try makePassage(first + sentence(51) + second + "短。")

        let selection = try #require(source.selectPassage(for: length))

        #expect([first, second].contains(selection.text))
    }

    @Test(
        "Tied exclusions keep the best available length, even when every longest span is excluded",
        arguments: [0, 1, 2, 3])
    func skipExcludedTies(excludedCount: Int) throws {
        let length = try #require(PassageLengthSelection(upperBound: 50))
        let longest = ["甲", "乙", "丙"].map { $0 + sentence(49) }
        let shorter = sentence(48)
        let source = try makePassage(([shorter] + longest).joined(separator: "\n"))
        let exclusions = longest.prefix(excludedCount).reduce(into: PassageExclusions()) {
            $0.markAsShown(PassageFingerprint($1))
        }

        let selection = try #require(source.selectPassage(for: length, excluding: exclusions))

        let remaining = longest.dropFirst(excludedCount)
        #expect(remaining.isEmpty ? selection.text == shorter : remaining.contains(selection.text))
    }

    @Test("Plain text stays available for manual practice but cannot supply a random work")
    func excludeManualText() throws {
        let length = try #require(PassageLengthSelection(upperBound: 50))
        let passage = Passage(text: "清晨。")

        #expect(passage.selectPassage(for: length) == nil)
        #expect(PracticeSession(passage: passage).passage.text == "清晨。")
    }

    /// - Parameter separator: An empty string for sentences or a newline for paragraphs.
    @Test("Every slider interval agrees with exhaustive selection", arguments: ["", "\n"])
    func compareAllIntervals(_ separator: String) throws {
        // Give each part a different length and label to catch skipped text and incorrect ties.
        let units = (0..<48).map { index in
            "\(index)" + sentence(10 + (index * 37) % 139)
        }
        let source = try makePassage(units.joined(separator: separator))
        let counts = units.map(\.count)

        for upperBound in PassageLengthSelection.upperBounds {
            let length = try #require(PassageLengthSelection(upperBound: upperBound))

            let selection = source.selectPassage(for: length)

            // Try all groups of consecutive parts to check the selection algorithm.
            var longest = 0
            var matches: [String] = []
            for start in units.indices {
                var count = 0
                for end in start..<units.count {
                    count += counts[end] + (end == start ? 0 : separator.count)
                    guard length.range.contains(count), count >= longest else {
                        continue
                    }
                    if count > longest {
                        longest = count
                        matches.removeAll()
                    }
                    matches.append(units[start...end].joined(separator: separator))
                }
            }

            if matches.isEmpty {
                #expect(selection == nil, "Expected no match for \(length.range)")
            } else {
                let result = try #require(selection, "Missing match for \(length.range)")
                #expect(matches.contains(result.text), "Wrong span for \(length.range)")
                #expect(result.isExcerpt)
            }
        }
    }

    // MARK: - Test Works

    /// - Parameter count: The desired character count including the full stop.
    /// - Returns: One sentence of the requested length.
    private func sentence(_ count: Int) -> String {
        String(repeating: "山", count: count - 1) + "。"
    }

    /// Creates a test passage with a license. No network request is needed.
    ///
    /// - Parameter text: The original text before cleanup.
    /// - Parameter category: The category that controls whether the text can be shortened.
    /// - Parameter isExcerpt: Whether the text is an excerpt.
    /// - Returns: A source passage with fixed publication details.
    /// - Throws: A test failure if the passage cannot be created.
    private func makePassage(
        _ text: String, category: PassageCategory = .chineseProse, isExcerpt: Bool = false
    ) throws -> Passage {
        let url = try #require(URL(string: "https://example.org/work"))
        let metadata = PassageMetadata(
            title: "山间", author: "作者", translator: nil, publicationDate: nil,
            url: url, license: "Public domain", licenseURL: nil, attribution: nil)
        return try #require(
            Passage(text: text, category: category, metadata: metadata, isExcerpt: isExcerpt))
    }
}
