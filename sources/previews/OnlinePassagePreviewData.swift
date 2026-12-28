#if DEBUG
import Foundation

/// Uses a local copy of 陋室铭 so Xcode previews work offline.
struct OnlinePassagePreviewData {
    let picker: OnlinePassagePicker
    let passage: Passage

    /// Creates a picker with its own settings so preview changes stay out of the app.
    ///
    /// - Parameter characterLimit: The starting value of the length slider.
    /// - Returns: The sample data, or `nil` if the work or its settings are unavailable.
    init?(characterLimit: Int = 100) {
        guard
            let url = URL(string: "https://zh.wikisource.org/w/index.php?oldid=14221006"),
            let previewSettings = UserDefaults(suiteName: "OnlinePassagePreview.\(characterLimit)")
        else {
            return nil
        }

        // Keep the preview consistent across reloads even as the live Wikisource catalog changes.
        let sampleText = """
            山不在高，有仙則名。水不在深，有龍則靈。斯是陋室，惟吾德馨。\
            苔痕上階綠，草色入簾青。談笑有鴻儒，往來無白丁。可以調素琴，閱金經。\
            無絲竹之亂耳，無案牘之勞形。南陽諸葛廬，西蜀子雲亭。孔子云：何陋之有？
            """
        let metadata = PassageMetadata.makeWikisourceMetadata(
            title: "陋室銘", author: "劉禹錫", url: url, copyrightNotice: "唐朝作品")
        guard let passage = Passage(text: sampleText, category: .classicalProse, metadata: metadata)
        else { return nil }
        self.passage = passage
        picker = OnlinePassagePicker(
            currentPassageText: "", userDefaults: previewSettings,
            provider: SamplePassageProvider(passage: passage))
        picker.selectLength(characterLimit)
        picker.prepareForPreview(with: passage)
    }
}

private struct SamplePassageProvider: PassageProvider {
    let passage: Passage
    let categories = Set(WikiPassageCatalog.queriesByCategory.keys)

    func resetSearch() {}

    func findPassage(
        preferredCategories: Set<PassageCategory>, length: PassageLengthSelection,
        excluding exclusions: PassageExclusions
    ) async throws -> PassageSearchResult {
        guard let match = passage.selectPassage(for: length, excluding: exclusions) else {
            return .exhausted
        }
        return .found(match)
    }
}
#endif
