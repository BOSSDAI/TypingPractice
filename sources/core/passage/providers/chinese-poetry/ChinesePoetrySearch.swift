import Foundation

/// Only volume references survive a draw. Reload the exact blob to try another work.
struct ChinesePoetrySearch {
    private let download: ChinesePoetrySource.DownloadData
    private var pending: [ChinesePoetrySource.VolumeReference]?

    init() {
        let client = PassageHTTPClient(timeout: 7)
        download = { try await client.fetch($0) }
    }

    /// Creates a search with a replacement GitHub transport.
    ///
    /// - Parameter download: Loads directory, license and volume responses.
    init(download: @escaping ChinesePoetrySource.DownloadData) {
        self.download = download
    }

    /// Discards the snapshot and its positions when filters change or the search expires.
    mutating func reset() {
        pending = nil
    }

    /// Checks for unvisited volumes or previously matched volumes in these categories.
    ///
    /// - Parameter categories: Eligible categories in this search pass.
    /// - Returns: Whether another request could yield a match.
    func hasMore(in categories: Set<PassageCategory>) -> Bool {
        guard let pending else {
            return !categories.isDisjoint(with: WikiPassageCatalog.classicalCategories)
        }
        return pending.contains { categories.contains($0.category) }
    }

    /// Tries one volume, leaving a failed download at the head of the queue.
    ///
    /// - Parameter category: The original category, or a permitted fallback category.
    /// - Parameter length: The selected range, unchanged across sources.
    /// - Parameter excluding: Text already used in practice or shown in this picker.
    /// - Parameter remaining: Requests available for this pass, including catalog discovery.
    /// - Returns: A match, or nil when the budget or this volume yielded none.
    /// - Throws: Transport, decoding and cancellation errors.
    mutating func findNextPassage(
        in category: PassageCategory, length: PassageLengthSelection, excluding: PassageExclusions,
        remaining: inout Int
    ) async throws -> Passage? {
        if pending == nil {
            let directoryAndLicenseCost = 2
            guard remaining >= directoryAndLicenseCost else {
                return nil
            }
            remaining -= directoryAndLicenseCost
            pending = try await ChinesePoetrySource.discoverVolumes(using: download).shuffled()
        }
        guard remaining > 0, let index = pending?.firstIndex(where: { $0.category == category }),
            let volume = pending?[index]
        else {
            return nil
        }
        remaining -= 1
        let volumeData = try await volume.fetchVolumeData(using: download)
        let edition = ChinesePoetryEdition(volume: volume, volumeData: volumeData)
        let passage = try await edition.selectPassage(for: length, excluding: excluding)
        pending?.remove(at: index)
        if passage != nil {
            pending?.append(volume)
        }
        return passage
    }
}
