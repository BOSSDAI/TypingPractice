import Foundation

/// One snapshot of Chinese Poetry. The Git tree identifies the edition even if the
/// default branch changes between discovering a volume and reading its contents.
nonisolated struct ChinesePoetrySource {
    private static let repositoryPath = "chinese-poetry/chinese-poetry"
    private static let apiBaseURL = URL(string: "https://api.github.com/repos/\(repositoryPath)")!
    private static let fileBaseURL = URL(string: "https://github.com/\(repositoryPath)/blob")!

    typealias DownloadData = @Sendable (URL) async throws -> Data

    struct VolumeReference: Equatable {
        let category: PassageCategory
        let sourceURL: URL
        let licenseURL: URL
        let bookTitle: String?
        let byteCount: Int?
        fileprivate let blobID: String

        /// Downloads the exact file identified by this volume reference.
        ///
        /// - Parameter download: Transport for the GitHub Git database API.
        /// - Returns: The original JSON bytes of the volume.
        /// - Throws: A transport or decoding error if the requested blob is unavailable or invalid.
        func fetchVolumeData(using download: DownloadData) async throws -> Data {
            try await fetchBlobData(blobID, using: download)
        }
    }

    private static func fetchBlobData(_ blobID: String, using download: DownloadData) async throws
        -> Data
    {
        struct GitHubBlobResponse: Decodable {
            let sha: String
            let encoding: String
            let content: String
        }
        let blobData = try await download(apiBaseURL.appending(path: "git/blobs/\(blobID)"))
        let blobResponse = try JSONDecoder().decode(GitHubBlobResponse.self, from: blobData)
        guard blobResponse.sha == blobID, blobResponse.encoding == "base64",
            let decodedData = Data(
                base64Encoded: blobResponse.content, options: .ignoreUnknownCharacters)
        else {
            throw URLError(.cannotDecodeContentData)
        }
        return decodedData
    }

    // The collection lists the original classics in Chinese but names each JSON file
    // in pinyin. Do not infer that an unlisted file is an ancient work from its folder.
    private static func parseBookTitles(in readmeData: Data) -> [String: String] {
        let introduction = String(decoding: readmeData, as: UTF8.self).prefix { $0 != "#" }
        var titlesByFileName: [String: String] = [:]
        for titleFragment in introduction.split(separator: "《", omittingEmptySubsequences: false)
            .dropFirst()
        {
            let title = String(titleFragment.prefix { $0 != "》" })
            guard !title.isEmpty, titleFragment.contains("》"),
                let pinyin = title.applyingTransform(.toLatin, reverse: false)?
                    .applyingTransform(.stripDiacritics, reverse: false)
            else {
                continue
            }
            titlesByFileName[pinyin.replacingOccurrences(of: " ", with: "")] = title
        }
        return titlesByFileName
    }

    private struct GitHubTreeResponse: Decodable {
        struct TreeEntry: Decodable {
            let path: String
            let sha: String
            let type: String
            let size: Int?

            var passageCategory: PassageCategory? {
                guard type == "blob", path.hasSuffix(".json") else {
                    return nil
                }
                let pathComponents = path.split(separator: "/")
                switch pathComponents.dropLast() {
                case ["御定全唐詩", "json"]:
                    let volumeNumber = pathComponents[2].dropLast(".json".count)
                    return !volumeNumber.isEmpty && volumeNumber.allSatisfy(\.isNumber)
                        ? .classicalPoetry : nil
                case ["四书五经"]:
                    return .classicalProse
                default:
                    return nil
                }
            }
        }
        let sha: String
        let truncated: Bool
        let tree: [TreeEntry]
    }

    private struct GitHubLicenseResponse: Decodable {
        struct LicenseIdentifier: Decodable {
            let key: String
        }
        let sha: String
        let license: LicenseIdentifier?
        let content: String
    }

    /// Lists the two supported collections only after checking the edition's license.
    /// Individual works still need to pass the collection's original-text checks.
    ///
    /// - Parameter download: Transport for the directory and its versioned license.
    /// - Returns: Candidate volumes, or none if reuse of this edition is unconfirmed.
    /// - Throws: A transport or decoding error, including an incomplete directory.
    @concurrent
    static func discoverVolumes(using download: DownloadData) async throws -> [VolumeReference] {
        let treeURL = apiBaseURL.appending(path: "git/trees/master")
            .appending(queryItems: [URLQueryItem(name: "recursive", value: "1")])
        let treeData = try await download(treeURL)
        let repositoryTree = try JSONDecoder().decode(GitHubTreeResponse.self, from: treeData)
        guard !repositoryTree.truncated else {
            throw URLError(.cannotParseResponse)
        }
        guard
            let licenseFile = repositoryTree.tree.first(where: {
                $0.path == "LICENSE" && $0.type == "blob"
            })
        else {
            return []
        }
        let licenseAPIURL = apiBaseURL.appending(path: "license")
            .appending(queryItems: [URLQueryItem(name: "ref", value: repositoryTree.sha)])
        let licenseResponse = try JSONDecoder().decode(
            GitHubLicenseResponse.self, from: await download(licenseAPIURL))
        guard licenseResponse.sha == licenseFile.sha, licenseResponse.license?.key == "mit",
            let licenseData = Data(
                base64Encoded: licenseResponse.content, options: .ignoreUnknownCharacters),
            String(decoding: licenseData, as: UTF8.self).contains("Copyright (c) 2016 JackeyGao")
        else {
            return []
        }
        var bookTitlesByFileName: [String: String] = [:]
        if let readmeFile = repositoryTree.tree.first(where: {
            $0.path == "四书五经/README.md" && $0.type == "blob"
        }) {
            bookTitlesByFileName = try await parseBookTitles(
                in: fetchBlobData(readmeFile.sha, using: download))
        }
        let editionURL = fileBaseURL.appending(path: repositoryTree.sha)
        return repositoryTree.tree.compactMap { entry in
            guard let category = entry.passageCategory else {
                return nil
            }
            let sourceURL = editionURL.appending(path: entry.path)
            let bookTitle = bookTitlesByFileName[
                sourceURL.deletingPathExtension().lastPathComponent]
            guard category != .classicalProse || bookTitle != nil else {
                return nil
            }
            return VolumeReference(
                category: category, sourceURL: sourceURL,
                licenseURL: editionURL.appending(path: licenseFile.path),
                bookTitle: bookTitle, byteCount: entry.size, blobID: entry.sha)
        }
    }
}
