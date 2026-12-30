#if DEBUG
/// A repeatable exercise with hand-picked selections, independent of the term classifier.
enum MistakeReviewExample {
    private enum Result {
        case correct, edited
        case corrected(String)
        case incorrect(String)
    }

    /// Every marked Han phrase is one proposed box, including the two adjacent single characters.
    static func makeAttempt() -> (session: PracticeSession, suggestions: [Range<Int>]) {
        let phrases: [(String, Result)] = [
            ("清晨", .corrected("清城")),
            ("，第一班列车慢慢驶出了小站。车厢里的人渐渐醒来，有人问我从哪里来。\n“我经过越后路", .correct),
            ("到", .incorrect("道")), ("长", .edited),
            ("野，走过了许多从前没有到过的地方。", .correct),
            ("冷", .corrected("玲")),
            ("天就要来了，我须到和暖一点的", .correct),
            ("地方", .corrected("的方")),
            ("去。”\n邻座的小姑娘", .correct),
            ("喜欢读书", .corrected("喜爱读舒")),
            ("，她说她最大的", .correct),
            ("喜好", .corrected("喜号")),
            ("是收集各个车站的印章。\n列车在 08:30 停靠 ", .correct),
            ("3", .incorrect("8")), ("B 站台", .correct),
            ("广播", .edited), ("响了", .correct), ("。", .incorrect("，")),
            ("\n我把车票夹进笔记本，透过车窗看着远处的山。云雾散开以后，河面映出一片", .correct),
            ("金色", .incorrect("今色")),
            ("的光。\n总有一些", .correct),
            ("地方", .edited),
            ("，走过很多次还是会想念。下一站，我们", .correct),
            ("再见", .incorrect("再建")),
        ]
        let passage = phrases.map { $0.0 }.joined()
        let session = PracticeSession(passage: Passage(builtInText: passage))
        var suggestions: [Range<Int>] = []
        for (text, result) in phrases {
            let start = session.committedCharacterCount
            var input = text
            switch result {
            case .correct:
                session.replaceCommittedSuffix(removing: 0, with: text)
                continue
            case .edited:
                session.recordKeystroke(isBackspace: true, isComposing: true)
            case .corrected(let first):
                session.replaceCommittedSuffix(removing: 0, with: first)
                session.replaceCommittedSuffix(removing: first.count, with: "")
            case .incorrect(let final):
                input = final
            }
            session.replaceCommittedSuffix(removing: 0, with: input)
            suggestions.append(start..<session.committedCharacterCount)
        }
        return (session, suggestions)
    }

    static func makeDraft() -> MistakeReviewDraft {
        let example = makeAttempt()
        return MistakeReviewDraft(session: example.session, suggestions: example.suggestions)
    }
}
#endif
