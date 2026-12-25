/// Search categories and entry points for online practice.
nonisolated enum WikiPassageCatalog {
    static let classicalCategories: Set<PassageCategory> = [.classicalPoetry, .classicalProse]

    /// Categories that can supply practice text through linked chapters.
    static let chapterCategories: Set<PassageCategory> = [
        .chineseFiction, .foreignFiction, .dailyConversation,
    ]

    /// Keep the original wiki spelling in category names and search terms.
    static let queriesByCategory: [PassageCategory: [WikiQuery]] = [
        .dailyConversation: [.search("incategory:官話")],
        .encyclopedia: [.category("地形"), .category("大气科学"), .category("光學")],
        .quotation: [
            .search(#"insource:"曰" incategory:說"#), .search(#"insource:"曰" incategory:論"#),
            .search(#"insource:"曰" incategory:記"#),
        ],
        .classicalPoetry: [
            .category("五言絕句"), .category("七言絕句"), .category("五言律詩"), .category("宋詞"),
            .category("元曲"),
        ],
        .chineseFiction: [.category("明朝小說"), .category("清朝小說"), .category("章回小說")],
        .chineseProse: [
            .search(#"insource:"type 雜文" insource:"pd" -insource:"Not-PD-US-old""#),
            .category("散文"),
        ],
        .foreignFiction: [.search(#"insource:"translation license" insource:"小說集""#)],
        .foreignProse: [.search(#"insource:"translation license" 小品文"#)],
        .classicalProse: [.category("記"), .category("說"), .category("論"), .category("銘")],
    ]
}
