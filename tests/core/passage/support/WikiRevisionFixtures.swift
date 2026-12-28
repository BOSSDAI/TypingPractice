@testable import TypingPractice

func makeProseRevision(
    _ title: String, _ text: String, id revisionID: Int = 31, author: String = "張三"
) -> WikiRevision {
    WikiRevision(
        site: .wikisource, title: title, id: revisionID,
        source: """
            {{Header|title=\(title)|author=\(author)|year=1082|type=記}}
            <onlyinclude>\(text)</onlyinclude>{{北宋作品}}
            """)
}
