import Foundation
import Testing

@testable import TypingPractice

struct ChinesePoetrySourceTests {
    @Test("New volumes and their credits come from the same tree")
    func discoverVolumes() async throws {
        let volumes = try await ChinesePoetrySource.discoverVolumes(using: chinesePoetryFixture())
        let poetryVolume = try #require(volumes.first)

        let volumeData = try await poetryVolume.fetchVolumeData(using: chinesePoetryFixture())

        #expect(volumes.map(\.category) == [.classicalPoetry, .classicalProse])
        #expect(poetryVolume.sourceURL.path.hasSuffix("/snapshot/御定全唐詩/json/987.json"))
        #expect(poetryVolume.licenseURL.path.hasSuffix("/snapshot/LICENSE"))
        #expect(volumes.last?.bookTitle == "新书")
        #expect(volumeData == Data("[]".utf8))
    }

    @Test(
        "Missing or contradictory license evidence excludes the whole edition",
        arguments: [("other", "mit"), ("notice", "unknown")])
    func rejectUnverifiedLicense(_ licenseBlobID: String, _ licenseKey: String) async throws {
        let download = chinesePoetryFixture(licenseBlobID: licenseBlobID, licenseKey: licenseKey)

        let volumes = try await ChinesePoetrySource.discoverVolumes(using: download)

        #expect(volumes.isEmpty)
    }

    @Test("A response for a different volume cannot supply the credited text")
    func rejectWrongVolume() async throws {
        let volumes = try await ChinesePoetrySource.discoverVolumes(using: chinesePoetryFixture())
        let poetryVolume = try #require(volumes.first)

        await #expect(throws: URLError(.cannotDecodeContentData)) {
            try await poetryVolume.fetchVolumeData(using: chinesePoetryFixture(blobID: "different"))
        }
    }
}

nonisolated func chinesePoetryFixture(
    licenseBlobID: String = "notice", licenseKey: String = "mit", blobID: String = "volume",
    contents: String = "[]"
) -> ChinesePoetrySource.DownloadData {
    { url in
        let encodedLicense = Data("Copyright (c) 2016 JackeyGao".utf8).base64EncodedString()
        let encodedVolume = Data(contents.utf8).base64EncodedString()
        let response: String
        switch url.lastPathComponent {
        case "master" where url.query == "recursive=1":
            response = """
                {"sha":"snapshot","truncated":false,"tree":[
                {"type":"blob","path":"LICENSE","sha":"notice"},
                {"type":"blob","path":"御定全唐詩/json/987.json","sha":"volume"},
                {"type":"blob","path":"四书五经/README.md","sha":"index"},
                {"type":"blob","path":"四书五经/xinshu.json","sha":"volume"},
                {"type":"blob","path":"四书五经/unknown.json","sha":"volume"},
                {"type":"blob","path":"四书五经/notes/file.json","sha":"notes"},
                {"type":"blob","path":"御定全唐詩/json/notes.json","sha":"notes"}]}
                """
        case "license" where url.query == "ref=snapshot":
            response = """
                {"sha":"\(licenseBlobID)","license":{"key":"\(licenseKey)"},"content":"\(encodedLicense)"}
                """
        case "index":
            let index = Data("《新书》".utf8).base64EncodedString()
            response = """
                {"sha":"index","encoding":"base64","content":"\(index)"}
                """
        case "volume":
            response = """
                {"sha":"\(blobID)","encoding":"base64","content":"\(encodedVolume)"}
                """
        default:
            throw URLError(.badURL)
        }
        return Data(response.utf8)
    }
}
