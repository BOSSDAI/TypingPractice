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
        fileprivate let blobID: String

        /// Downloads the exact file identified by this volume reference.
        ///
        /// - Parameter download: Transport for the GitHub Git database API.
        /// - Returns: The original JSON bytes of the volume.
        /// - Throws: A transport or decoding error if the requested blob is unavailable or invalid.
        func fetchVolumeData(using download: DownloadData) async throws -> Data {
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
    }

    private struct GitHubTreeResponse: Decodable {
        struct TreeEntry: Decodable {
            let path: String
            let sha: String
            let type: String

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
        let editionURL = fileBaseURL.appending(path: repositoryTree.sha)
        return repositoryTree.tree.compactMap { entry in
            guard let category = entry.passageCategory else {
                return nil
            }
            return VolumeReference(
                category: category, sourceURL: editionURL.appending(path: entry.path),
                licenseURL: editionURL.appending(path: licenseFile.path), blobID: entry.sha)
        }
    }
}
