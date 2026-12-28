import Testing

@testable import TypingPractice

struct GlossaryEntryTests {
    @Test(
        "Keep only clean definitions for the exact translated topic", arguments: ["test", "other"])
    func filterDefinitions(_ topic: String) {
        let entry = GlossaryEntry(directory: "files/zh-cn/glossary/test", revision: "snapshot")
        let document = """
            ---
            title: 测试
            slug: Glossary/\(topic)
            l10n:
              sourceCommit: 0123456789012345678901234567890123456789
            ---
            **测试**用于验证[程序](/example)的行为。

            测试{{unknown}}。

            ## 参考资料

            测试不应包含导航。
            """

        let definitions = entry.extractParagraphs(from: document)

        #expect(definitions.map(\.text) == (topic == "test" ? ["测试用于验证程序的行为。"] : []))
    }
}
