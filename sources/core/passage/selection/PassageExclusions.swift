import CryptoKit
import Foundation

/// A normalized work or chapter and a half-open range of Swift characters within it.
nonisolated struct ExcerptPosition: Equatable, Codable {
    let source: Data
    let range: Range<Int>

    /// Rejects near-identical excerpts even if their starting sentences differ.
    ///
    /// - Parameter other: A previous selection in the same coordinate system.
    /// - Returns: Whether at least 80% of the longer selection is shared.
    func overlapsMost(of other: Self) -> Bool {
        guard source == other.source, range.overlaps(other.range) else {
            return false
        }
        let shared = min(range.upperBound, other.range.upperBound)
            - max(range.lowerBound, other.range.lowerBound)
        return shared * 5 >= max(range.count, other.range.count) * 4
    }
}

nonisolated struct PassageFingerprint: Equatable, Codable {
    let digest: Data
    let position: ExcerptPosition?

    /// Identifies text across editions without keeping a copy of the exercise.
    ///
    /// - Parameter text: Cleaned, simplified practice text.
    /// - Parameter position: Location within a longer source, when known.
    init(_ text: String, position: ExcerptPosition? = nil) {
        digest = Data(SHA256.hash(data: Data(text.precomposedStringWithCanonicalMapping.utf8)))
        self.position = position
    }
}

/// Exact repeats across sources and overlapping selections from the same chapter.
nonisolated struct PassageExclusions: ExpressibleByArrayLiteral {
    private var digests: Set<Data> = []
    private var positions: [ExcerptPosition] = []

    init(arrayLiteral elements: String...) {
        for text in elements {
            insert(PassageFingerprint(text))
        }
    }

    /// Excludes a confirmed or previewed selection from subsequent draws.
    ///
    /// - Parameter fingerprint: Text digest and optional position of the selection.
    mutating func insert(_ fingerprint: PassageFingerprint) {
        digests.insert(fingerprint.digest)
        if let position = fingerprint.position {
            positions.append(position)
        }
    }

    /// Checks a selection, avoiding string allocation for overlaps known by position.
    ///
    /// - Parameter text: Candidate text, evaluated only when an exact match is possible.
    /// - Parameter position: Candidate range within a longer work.
    /// - Returns: Whether a previous selection rules out this candidate.
    func contains(_ text: @autoclosure () -> String, at position: ExcerptPosition? = nil) -> Bool {
        if let position, positions.contains(where: { position.overlapsMost(of: $0) }) {
            return true
        }
        return !digests.isEmpty && digests.contains(PassageFingerprint(text()).digest)
    }
}
