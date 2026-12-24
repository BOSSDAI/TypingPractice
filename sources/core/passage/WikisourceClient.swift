import Foundation

/// Provides access to Wikisource page revisions.
protocol WikisourceClient {
    /// Returns the source and permanent link for the requested revision.
    func fetchPageRevision(id: Int) async throws -> WikisourcePageRevision
}

/// The source and attribution link for the same version of a Wikisource page.
struct WikisourcePageRevision {
    let id: Int
    let title: String
    let contentModel: String
    let source: String
    let permalink: URL
}
