import Foundation
import Testing

@testable import TypingPractice

struct TranslatedStoryTests {
    private let story = TranslatedStory(
        file: .init(path: "zh/9999_旅程.md", sha: "blob", type: "blob", size: nil),
        revision: "tree", license: "https://creativecommons.org/licenses/by/3.0/")

    @Test(
        "Check the translator and the individual license before using the text",
        arguments: ["* Translation: 乙", "* Translation: ", "* License: [CC-BY-NC]"])
    func requireCredits(_ line: String) {
        let source =
            "# 旅程\n##\n从前有一只小鸟。\n##\n* License: [CC-BY]\n* Text: 甲\n\(line)\n* Language: zh"

        let result = story.passage(from: source)

        if line == "* Translation: 乙" {
            #expect(result?.metadata?.translator == "乙")
            #expect(result?.metadata?.author == "甲")
            #expect(result?.text == "从前有一只小鸟。")
            #expect(result?.category == .foreignFiction)
        } else {
            #expect(result == nil)
        }
    }
}
