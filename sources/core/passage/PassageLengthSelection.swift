/// The character range the user selects for a random passage.
nonisolated struct PassageLengthSelection: Equatable {
    static let step = 50
    static let defaultUpperBound = 500
    static let maximumUpperBound = 3_000
    static let upperBounds = Array(stride(from: step, through: maximumUpperBound, by: step))

    let range: ClosedRange<Int>

    /// The first choice includes every nonempty passage up to 50 characters.
    ///
    /// - Parameter upperBound: The largest number of characters allowed for this slider value.
    /// - Returns: The selected range, or `nil` if the limit is not a supported slider value.
    init?(upperBound: Int) {
        guard Self.upperBounds.contains(upperBound) else {
            return nil
        }
        range = (upperBound - Self.step + 1)...upperBound
    }
}
