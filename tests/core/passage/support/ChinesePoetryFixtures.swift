import Foundation

@testable import TypingPractice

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
