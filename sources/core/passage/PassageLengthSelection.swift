/// The character range the user selects for a random passage.
struct PassageLengthSelection: Equatable {
    static let step = 50
    static let defaultUpperBound = 500
    static let upperBounds = Array(stride(from: step, through: 3_000, by: step))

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
