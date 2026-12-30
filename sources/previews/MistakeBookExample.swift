#if DEBUG && os(macOS)
import Foundation

/// Deterministic sample scores and relative dates. No session or database is read or updated.
enum MistakeBookExample {
    static func makeDraft(now: Date = .now) -> MistakeBookDraft {
        let calendar = Calendar.current
        func daysAgo(_ days: Int) -> Date {
            calendar.date(byAdding: .day, value: -days, to: now) ?? now
        }
        func row(_ text: String, _ attempts: Int, _ errors: Int, _ last: Int, _ added: Int)
            -> MistakeBookEntry
        {
            MistakeBookEntry(
                text: text, added: daysAgo(added), correct: attempts - errors, errors: errors,
                lastPractice: attempts == 0 ? nil : daysAgo(last))
        }
        var entries = [
            row("凝然", 0, 0, 0, 0), row("唇", 4, 3, 0, 0), row("喜好", 12, 5, 0, 1),
            row("微笑", 18, 2, 0, 1), row("韵", 6, 4, 1, 1), row("不约而同", 8, 2, 0, 3),
            row("清晨", 16, 1, 1, 3), row("稍", 5, 3, 2, 4), row("眼光", 12, 3, 3, 5),
            row("断断续续", 10, 4, 1, 6), row("凝", 7, 1, 5, 8), row("吕马童", 9, 0, 7, 10),
            row("颇", 5, 2, 1, 12), row("长野", 1, 1, 10, 13), row("𠮷", 1, 0, 5, 14),
            row("〇", 0, 0, 0, 15), row("千里之行始于足下", 3000, 1234, 1, 16),
            row("繁體字", 10, 3, 8, 20), row("一", 1000, 1, 0, 24),
        ]
        let terms = """
            喜 喜欢 好 好奇 爱好 偏好 清 清楚 清晰 晨 晨光 晨曦 冷 冷天 凛冽
            伶俐 炊烟 栩栩如生 玲珑 窗棂 雾霭 黄昏 广播 地方 再见 站台 旅途
            斟酌 酝酿 琢磨 反复 揣摩 推敲 趑趄 踌躇 迟疑 犹豫不决 恍然大悟
            戊 戌 戍 己 已 巳 形 型 辨 辩 瓣 辫 侯 候 即 既 等候 候鸟
            练习 练习曲 习惯 键盘 键位 速度 准确 正确率 输入法 五笔 字根 拆分
            海棠 梧桐 芙蓉 橘子 石榴 竹林 江南 小桥流水 春暖花开 落英缤纷
            雪 雨 霜 霞 露 雾 云 风 云雾 云霞 朝霞 朝阳 阳光 光阴 光阴似箭
            瞬息万变 一蹴而就 水到渠成 一丝不苟 迫不及待 举一反三 坚持不懈
            万事开头难 过犹不及 熟能生巧 读书 读书破万卷 读万卷书行万里路
            行 银行 行走 重 重复 重要 长 长江 成长 乐 音乐 快乐 着 著 龙 龍
            龘 齉 㐂 𠀀 𠮷野家 一心一意 心心相印 相辅相成
            """
        let attempts = [0, 1, 3, 5, 6, 10, 12, 20, 48, 100, 216, 1024]
        for (index, term) in terms.split(whereSeparator: \.isWhitespace).enumerated() {
            let count = attempts[index % attempts.count]
            let errors = count * ((index * 7) % 11) / 10
            let added = 25 + index * 4
            let last = (index * 17) % added
            entries.append(row(String(term), count, errors, last, added))
        }
        return MistakeBookDraft(entries: entries)
    }
}
#endif
