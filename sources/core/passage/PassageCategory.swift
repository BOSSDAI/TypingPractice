/// Categories available for random practice, independent of the source website.
nonisolated enum PassageCategory: String, CaseIterable {
    case classicalPoetry
    case classicalProse
    case chineseFiction
    case chineseProse
    case foreignFiction
    case foreignProse
    case dailyConversation
    case encyclopedia
    case quotation

    /// Splitting a complete conversation or encyclopedia selection can change its meaning.
    var allowsShorterExcerpts: Bool {
        switch self {
        case .classicalPoetry, .dailyConversation, .quotation, .encyclopedia: false
        default: true
        }
    }
}
