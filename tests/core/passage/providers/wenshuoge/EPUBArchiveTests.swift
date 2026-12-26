import Foundation
import Testing

@testable import TypingPractice

struct EPUBArchiveTests {
    // Local ZIP records for a stored mimetype and a deflated UTF-8 chapter.
    private let fixture =
        "UEsDBBQAAAAAABtMml1vYassFAAAABQAAAAIAAAAbWltZXR5cGVhcHBsaWNhdGlvbi9lcHViK3ppcFBLAwQUAAAACAAbTJpdU14F2A8AAAANAAAAEwAAAE9FQlBTL0NoYXB0ZXIxLmh0bWyzKbB7unHj44YmG/0COwBQSwECFAMUAAAAAAAbTJpdb2GrLBQAAAAUAAAACAAAAAAAAAAAAAAAgAEAAAAAbWltZXR5cGVQSwECFAMUAAAACAAbTJpdU14F2A8AAAANAAAAEwAAAAAAAAAAAAAAgAE6AAAAT0VCUFMvQ2hhcHRlcjEuaHRtbFBLBQYAAAAAAgACAHcAAAB6AAAAAAA="

    @Test("Read an individual chapter and reject an absent path")
    func readChapter() throws {
        let data = try #require(Data(base64Encoded: fixture))
        let archive = try #require(EPUBArchive(data))

        let text = archive.text("OEBPS/Chapter1.html")

        #expect(text == "<p>山。</p>")
        #expect(archive.text("Chapter1.html") == nil)
    }

    @Test("Invalid or truncated local records are not readable", arguments: [0, 7, 32, 55, 84])
    func rejectTruncation(count: Int) throws {
        let data = try #require(Data(base64Encoded: fixture))

        let archive = EPUBArchive(Data(data.prefix(count)))

        #expect(archive == nil)
    }

    @Test("A mismatched CRC prevents use of damaged text")
    func rejectCorruptChapter() throws {
        var data = try #require(Data(base64Encoded: fixture))
        data[58 + 14] ^= 1
        let archive = try #require(EPUBArchive(data))

        #expect(archive.text("OEBPS/Chapter1.html") == nil)
    }
}
