import Foundation
import Testing

@testable import TypingPractice

struct WenshuogeBookTests {
    @Test("A dynamic list skips editions without evidence and merges duplicate works")
    func filterCatalog() throws {
        let data = Data("""
            编号,书名,副标题,作者,译者,简介,总字数
            78,新作,,张三,NULL,明代张三写的白话小说。,15000
            79,新作,,张三,,明代张三写的白话小说。,15000
            80,小记,,李四,,清代李四所作散文。,24000
            81,外文,,张三,王五,明代张三写的小说。,25000
            82,不确定,,张三,,张三的小说。,15000
            83,不一致,,李四,,明代张三的小说。,15000
            84,新编,,张三,,明代张三的小说，经现代整理。,15000
            """.utf8)

        let books = try WenshuogeBook.parse(data, revision: "snapshot")

        #expect(books.map(\.id) == ["78", "80"])
        #expect(books.map(\.genre) == [.chineseFiction, .chineseProse])
        #expect(books.first?.hasDialogue == true)
    }
}
