import Foundation

/// Most recent first. Manual text and unconfirmed previews never enter this list.
struct RecentPassages {
    private static let key = "randomPassage.recentSelections"
    private static let limit = 10
    private let defaults: UserDefaults

    /// Uses the same preferences as the picker's filters.
    ///
    /// - Parameter defaults: Settings shared across picker windows.
    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    var fingerprints: [PassageFingerprint] {
        guard let data = defaults.data(forKey: Self.key),
            let saved = try? JSONDecoder().decode([PassageFingerprint].self, from: data)
        else {
            return []
        }
        return Array(saved.prefix(Self.limit))
    }

    /// Moves a confirmed exercise to the front without storing its text or publication details.
    ///
    /// - Parameter passage: Selection being loaded for practice.
    func record(_ passage: Passage) {
        let fingerprint = passage.fingerprint
        let others = fingerprints.filter { $0.digest != fingerprint.digest }
        let recent = [fingerprint] + others.prefix(Self.limit - 1)
        if let data = try? JSONEncoder().encode(recent) {
            defaults.set(data, forKey: Self.key)
        }
    }
}
