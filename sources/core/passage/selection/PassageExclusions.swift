import CryptoKit
import Foundation

/// A normalized work or chapter and a half-open range of Swift characters within it.
nonisolated struct ExcerptPosition: Equatable, Codable {
    let sourceDigest: Data
    let range: Range<Int>

    // Keep the original key so saved excerpts survive app updates.
    private enum CodingKeys: String, CodingKey {
        case sourceDigest = "source"
        case range
    }

    /// Rejects near-identical excerpts even if their starting sentences differ.
    ///
    /// - Parameter other: A previous selection in the same coordinate system.
    /// - Returns: Whether at least 80% of the longer selection is shared.
    func overlapsMost(of other: Self) -> Bool {
        guard sourceDigest == other.sourceDigest, range.overlaps(other.range) else {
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
    let authorDigest: Data?

    /// All excerpts of the same text share its digest, even when their ranges do not overlap.
    var sourceDigest: Data {
        position?.sourceDigest ?? digest
    }

    /// Identifies text across editions without keeping a copy of the exercise.
    ///
    /// - Parameter text: Cleaned, simplified practice text.
    /// - Parameter position: Location within a longer source, when known.
    /// - Parameter author: Original author credit, if available. Older records omit this digest.
    init(_ text: String, position: ExcerptPosition? = nil, author: String? = nil) {
        digest = Self.hash(text)
        self.position = position
        authorDigest = author.map { Self.hash($0.simplifiedChinese) }
    }

    private static func hash(_ text: String) -> Data {
        Data(SHA256.hash(data: Data(text.precomposedStringWithCanonicalMapping.utf8)))
    }
}

/// Exact repeats across sources and overlapping selections from the same chapter.
nonisolated struct PassageExclusions: ExpressibleByArrayLiteral {
    private var recentlyLoaded: [PassageFingerprint] = []
    private var loadedOrPreviewed: [PassageFingerprint] = []
    private var excludedTextDigests: Set<Data> = []
    private var excludedPositions: [ExcerptPosition] = []

    /// Keeps the current exercise strictly excluded even when recent matches are needed.
    ///
    /// - Parameter currentText: The passage open in the practice window.
    /// - Parameter recent: Previously loaded selections, newest first.
    init(currentText: String, recent: [PassageFingerprint]) {
        recentlyLoaded = recent
        loadedOrPreviewed = recent
        let current = PassageFingerprint(currentText)
        exclude(recent.first { $0.digest == current.digest } ?? current)
    }

    init(arrayLiteral elements: String...) {
        for text in elements {
            markAsShown(PassageFingerprint(text))
        }
    }

    /// Finds the last time the candidate or a substantially overlapping excerpt was loaded.
    ///
    /// - Parameter candidate: A match that already passed the mandatory exclusions.
    /// - Returns: Zero for the most recent exercise, or nil for a new selection.
    func recentIndex(of candidate: PassageFingerprint) -> Int? {
        recentlyLoaded.firstIndex { previous in
            if let position = candidate.position, let other = previous.position,
                position.overlapsMost(of: other)
            {
                return true
            }
            return candidate.digest == previous.digest
        }
    }

    /// Ranks new sources first, then authors seen least recently, including previews.
    ///
    /// - Parameter candidate: A fresh selection that passed the mandatory exclusions.
    /// - Returns: Larger values are preferred. An unknown author ranks like an unseen one.
    func preference(for candidate: PassageFingerprint) -> (source: Int, author: Int) {
        let source = loadedOrPreviewed.firstIndex { $0.sourceDigest == candidate.sourceDigest }
        let author = candidate.authorDigest.flatMap { digest in
            loadedOrPreviewed.firstIndex { $0.authorDigest == digest }
        }
        return (source ?? .max, author ?? .max)
    }

    /// Excludes the selection and counts its work and author as seen for future draws.
    ///
    /// - Parameter fingerprint: Text digest and optional position of the selection.
    mutating func markAsShown(_ fingerprint: PassageFingerprint) {
        loadedOrPreviewed.insert(fingerprint, at: 0)
        exclude(fingerprint)
    }

    /// Rules out a match without counting it as a newly displayed preview.
    ///
    /// - Parameter fingerprint: The current exercise or a reserved history match.
    mutating func exclude(_ fingerprint: PassageFingerprint) {
        excludedTextDigests.insert(fingerprint.digest)
        if let position = fingerprint.position {
            excludedPositions.append(position)
        }
    }

    /// Checks a selection, avoiding string allocation for overlaps known by position.
    ///
    /// - Parameter text: Candidate text, evaluated only when an exact match is possible.
    /// - Parameter position: Candidate range within a longer work.
    /// - Returns: Whether a previous selection rules out this candidate.
    func contains(_ text: @autoclosure () -> String, at position: ExcerptPosition? = nil) -> Bool {
        if let position, excludedPositions.contains(where: { position.overlapsMost(of: $0) }) {
            return true
        }
        return !excludedTextDigests.isEmpty
            && excludedTextDigests.contains(PassageFingerprint(text()).digest)
    }
}
