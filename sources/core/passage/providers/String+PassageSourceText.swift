import Foundation

/// Text operations shared by the online sources. Each provider owns its markup rules.
nonisolated extension String {
    /// The text without leading or trailing whitespace and newlines.
    var trimmedText: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Replaces every match of a markup pattern.
    ///
    /// - Parameter pattern: The regular expression to match.
    /// - Parameter replacement: The replacement template, which may reference captures such as `$1`.
    /// - Returns: The resulting text, unchanged if the pattern has no matches.
    func replaceMarkup(_ pattern: String, with replacement: String) -> String {
        replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
    }

    /// Checks the text for matching markup.
    ///
    /// - Parameter pattern: The regular expression to match.
    /// - Returns: `true` if the pattern matches anywhere in the text.
    func containsMarkup(_ pattern: String) -> Bool {
        range(of: pattern, options: .regularExpression) != nil
    }

    /// Returns the full text of every match in source order.
    ///
    /// - Parameter pattern: A regular expression for the current source format.
    /// - Returns: The matched strings, or an empty array for unsupported patterns.
    func matches(of pattern: String) -> [String] {
        matches(of: pattern, capture: 0)
    }

    /// Keeps attribution and the entire quoted utterance together across editions.
    var quotations: [String] {
        matches(of: Self.attributedQuotation, capture: 1)
    }

    private static let attributedQuotation =
        #"(?:^|[。！？\n])\s*((?:[\p{Han}]{1,10}|《[^《》\n]{1,15}》)(?:曰|云)[：:](?:「[^「」“”\n]+[。！？]」|“[^「」“”\n]+[。！？]”))"#

    private func matches(of pattern: String, capture: Int) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern),
            capture <= regex.numberOfCaptureGroups
        else {
            return []
        }
        return regex.matches(in: self, range: NSRange(startIndex..., in: self)).compactMap {
            guard let range = Range($0.range(at: capture), in: self) else {
                return nil
            }
            return String(self[range])
        }
    }
}
