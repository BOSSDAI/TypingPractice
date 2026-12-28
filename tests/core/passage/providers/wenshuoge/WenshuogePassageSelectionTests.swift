import Testing

@testable import TypingPractice

struct WenshuogePassageSelectionTests {
    private let book = WenshuogeBook(
        id: "42", title: "新作", author: "张三",
        genre: .chineseFiction, revision: "abc", hasDialogue: true)

    @Test(
        "Only matching credits and a clear adaptation notice unlock chapters",
        arguments: [("张三", true), ("李四", true), ("张三", false)])
    func checkEdition(author: String, licensed: Bool) {
        let manifest = """
            <dc:title>新作</dc:title><dc:creator>\(author)</dc:creator><dc:publisher>文硕阁</dc:publisher>
            <dc:identifier>https://wenshuoge.com/book/42/</dc:identifier>
            <item href="Chapter123.html"/><item href="notices.html"/>
            """
        let notice = licensed ? "本书属于公版书，可以复制、赠送或改编" : "本书属于公版书"

        let files = book.chapters(manifest: manifest, notice: notice)

        #expect(files == (author == "张三" && licensed ? ["Chapter123.html"] : []))
    }

    @Test("Notes break continuity and dialogue retains both speakers")
    func extractChapter() {
        let html = """
            <h1>第一回</h1><p>路人问：“茶多少钱？”店家答道：“两文。”</p>
            <p>【注】茶价</p><p>客人曰：“坐看云起。”</p>
            """

        let dialogue = book.selections(in: html, category: .dailyConversation)
        let prose = book.selections(in: html, category: .chineseFiction)
        let quotations = book.selections(in: html, category: .quotation)

        #expect(dialogue == ["“茶多少钱？”\n“两文。”"])
        #expect(prose.count == 2)
        #expect(quotations == ["客人曰：“坐看云起。”"])
    }
}
