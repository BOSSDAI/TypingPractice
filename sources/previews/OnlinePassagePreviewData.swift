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
        guard let work = WikisourceWork.reviewedWorks.first(where: { $0.revisionID == 14221006 }),
            let url = URL(string: "https://zh.wikisource.org/w/index.php?oldid=\(work.revisionID)"),
            let settings = UserDefaults(suiteName: "OnlinePassagePreview.\(characterLimit)")
        else {
            return nil
        }

        let source = """
            <onlyinclude>山不在高，有仙則名。水不在深，有龍則靈。斯是陋室，惟吾德馨。\
            苔痕上階綠，草色入簾青。談笑有鴻儒，往來無白丁。可以調素琴，閱金經。\
            無絲竹之亂耳，無案牘之勞形。南陽諸葛廬，西蜀子雲亭。孔子云：何陋之有？</onlyinclude>
            \(work.copyrightTemplate)
            """
        guard let passage = try? work.makePassage(from: source, sourceURL: url) else {
            return nil
        }
        self.passage = passage
        let revision = WikisourcePageRevision(
            id: work.revisionID, title: work.title, contentModel: "wikitext",
            source: source, permalink: url)
        picker = OnlinePassagePicker(
            currentPassageText: "", userDefaults: settings,
            wikisourceClient: PreviewWikisourceClient(revision: revision), reviewedWorks: [work])
        picker.selectLength(characterLimit)
        picker.prepareForPreview(with: passage)
    }
}

private struct PreviewWikisourceClient: WikisourceClient {
    let revision: WikisourcePageRevision

    /// Returns the local page without sending a network request.
    ///
    /// - Parameter id: The requested Wikisource revision ID.
    /// - Returns: The sample page used in the preview.
    /// - Throws: A URL error if the picker requests a different revision.
    func fetchPageRevision(id: Int) async throws -> WikisourcePageRevision {
        guard id == revision.id else { throw URLError(.resourceUnavailable) }
        return revision
    }
}
#endif
