/// Defaults shared by practice windows on all platforms.
enum PracticeConfiguration {
    static let initialPassageText = "清晨，阳光穿过树叶，落在窗前的书页上。"

    private static let passageTexts = [
        initialPassageText,
        "雨停了，屋檐还在滴水。巷口的修车师傅搬出小板凳，坐在门前给一辆旧自行车补胎。",
        "末班车开到桥上时，河对岸的灯刚好亮了。她把车窗推开一条缝，听见远处传来轮船的汽笛声。",
        "午后的图书馆很安静。有人轻轻翻过一页书，又把一枚银杏叶夹回原处。",
        "爷爷在院子里摆好棋盘，抬头问我：“今天这盘棋，你想先走哪一步？”",
        "小店每天只卖两锅豆花。早起的人端着碗坐在树下，边吃边聊，等太阳慢慢爬上山头。",
    ]

    static func randomPassageText(excluding currentPassageText: String) -> String {
        passageTexts.filter { $0 != currentPassageText }.randomElement() ?? initialPassageText
    }
}
