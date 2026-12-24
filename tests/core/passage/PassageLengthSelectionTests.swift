import Testing

@testable import TypingPractice

@MainActor
struct PassageLengthSelectionTests {
    @Test("The first range includes short poems and ends at 50 characters")
    func includeShortPoems() throws {
        let first = try #require(PassageLengthSelection(upperBound: 50))

        #expect(first.range == 1...50)
        #expect(!first.range.contains(0))
    }

    @Test("The default exercise targets 451 to 500 characters")
    func defaultRange() throws {
        let selection = try #require(
            PassageLengthSelection(upperBound: PassageLengthSelection.defaultUpperBound))

        #expect(selection.range == 451...500)
    }

    @Test("All 60 ranges cover 1 through 3,000 exactly once")
    func coverEveryLength() throws {
        let choices = try PassageLengthSelection.upperBounds.map { upperBound in
            try #require(PassageLengthSelection(upperBound: upperBound))
        }

        #expect(choices.count == 60)
        #expect(choices.last?.range == 2_951...3_000)
        #expect(choices.flatMap(\.range) == Array(1...3_000))
    }

    @Test(
        "Only slider boundaries are valid upper bounds", arguments: [-50, 0, 1, 51, 3_001, 3_050])
    func rejectInvalidUpperBound(_ upperBound: Int) {
        #expect(PassageLengthSelection(upperBound: upperBound) == nil)
    }
}
