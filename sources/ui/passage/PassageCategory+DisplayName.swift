import SwiftUI

extension PassageCategory {
    var displayName: LocalizedStringKey {
        switch self {
        case .classicalPoetry: "古诗词曲"
        case .classicalProse: "古文"
        case .chineseFiction: "中国小说"
        case .chineseProse: "中国散文"
        case .foreignFiction: "外国小说"
        case .foreignProse: "外国散文"
        case .dailyConversation: "日常对话"
        case .encyclopedia: "百科知识"
        case .quotation: "名言佳句"
        }
    }
}
