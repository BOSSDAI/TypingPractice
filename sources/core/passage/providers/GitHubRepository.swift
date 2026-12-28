import Foundation

/// Only accept identifiers from the configured repository. Never follow URLs supplied by a catalog.
nonisolated struct GitHubRepository {
    typealias Download = @Sendable (URL) async throws -> Data

    struct Tree: Decodable {
        let sha: String
        let truncated: Bool
        let tree: [Entry]
    }

    struct Entry: Decodable {
        let path: String
        let sha: String
        let type: String
        let size: Int?
    }

    let name: String
    var apiBaseURL: URL {
        URL(string: "https://api.github.com/repos")!.appending(path: name)
    }

    /// Builds a link to an exact edition for the source details view.
    ///
    /// - Parameter revision: Git tree or commit used during discovery.
    /// - Returns: Base URL for files at this revision.
    func makeEditionURL(at revision: String) -> URL {
        URL(string: "https://github.com")!.appending(path: name).appending(path: "blob/\(revision)")
    }

    /// Fetches a repository tree and rejects truncated listings.
    ///
    /// - Parameters:
    ///   - ref: Branch or current default branch.
    ///   - recursive: Include files below the root directory.
    ///   - download: GitHub API transport.
    /// - Returns: A complete directory with its immutable tree ID.
    /// - Throws: A network or decoding error, including a truncated directory.
    func fetchTree(_ ref: String = "HEAD", recursive: Bool = false, using download: Download)
        async throws -> Tree
    {
        var url = apiBaseURL.appending(path: "git/trees/\(ref)")
        if recursive {
            url.append(queryItems: [URLQueryItem(name: "recursive", value: "1")])
        }
        let result = try JSONDecoder().decode(Tree.self, from: await download(url))
        guard !result.truncated else {
            throw URLError(.cannotParseResponse)
        }
        return result
    }

    /// Reads file bytes only if GitHub returned the requested object.
    ///
    /// - Parameters:
    ///   - id: Blob ID in the selected tree.
    ///   - download: GitHub API transport.
    /// - Returns: Decoded file contents.
    /// - Throws: A transport error or an error decoding the requested blob.
    func fetchBlob(_ id: String, using download: Download) async throws -> Data {
        struct Blob: Decodable {
            let sha: String
            let encoding: String
            let content: String
        }
        let data = try await download(apiBaseURL.appending(path: "git/blobs/\(id)"))
        let blob = try JSONDecoder().decode(Blob.self, from: data)
        guard blob.sha == id, blob.encoding == "base64",
            let contents = Data(base64Encoded: blob.content, options: .ignoreUnknownCharacters)
        else {
            throw URLError(.cannotDecodeContentData)
        }
        return contents
    }

    /// Fetches one file or directory at the same revision as the catalog.
    ///
    /// - Parameters:
    ///   - path: Path within this repository.
    ///   - revision: Git object ID of the catalog.
    ///   - download: GitHub API transport.
    /// - Returns: The requested contents response, or nil if the catalog lists a missing file.
    /// - Throws: A transport or decoding error.
    func fetchContents<T: Decodable>(_ path: String, at revision: String, using download: Download)
        async throws -> T?
    {
        let url = apiBaseURL.appending(path: "contents/\(path)")
            .appending(queryItems: [URLQueryItem(name: "ref", value: revision)])
        do {
            return try JSONDecoder().decode(T.self, from: await download(url))
        } catch URLError.fileDoesNotExist {
            return nil
        }
    }
}
