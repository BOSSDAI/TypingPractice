import Foundation

/// One snapshot of Chinese Poetry. The Git tree identifies the edition even if the
/// default branch changes between discovering a volume and reading its contents.
nonisolated struct ChinesePoetrySource {
    private static let repository = GitHubRepository(name: "chinese-poetry/chinese-poetry")
    typealias DownloadData = GitHubRepository.Download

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
            try await repository.fetchBlob(blobID, using: download)
        }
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

    private static func passageCategory(for entry: GitHubRepository.Entry) -> PassageCategory? {
        let path = entry.path
        guard entry.type == "blob", path.hasSuffix(".json") else {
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
        let repositoryTree = try await repository.fetchTree(
            "master", recursive: true, using: download)
        guard
            let licenseFile = repositoryTree.tree.first(where: {
                $0.path == "LICENSE" && $0.type == "blob"
            })
        else {
            return []
        }
        let licenseAPIURL = repository.apiBaseURL.appending(path: "license")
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
                in: repository.fetchBlob(readmeFile.sha, using: download))
        }
        let editionURL = repository.makeEditionURL(at: repositoryTree.sha)
        return repositoryTree.tree.compactMap { entry in
            guard let category = passageCategory(for: entry) else {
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
