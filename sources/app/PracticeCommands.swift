#if os(macOS)
import SwiftUI

/// Routes application menu commands to the practice window.
struct PracticeCommands: Commands {
    @FocusedValue(PracticeWorkspace.self) private var workspace

    private let projectURL = URL(string: "https://github.com/BOSSDAI/TypingPractice")!

    private var textSizeStep: Int { workspace?.textSizeStep ?? 0 }
    private let sizeRange = PracticeWorkspace.textSizeSteps

    var body: some Commands {
        CommandMenu("统计") {
            StatisticsMenu()
                .disabled(workspace == nil)
        }

        CommandGroup(replacing: .newItem) {}

        CommandMenu("载文") {
            Group {
                Button("打开写字板…") { workspace?.passageDialog = .editor }
                    .keyboardShortcut("o")
                Button("网络文章…") { workspace?.passageDialog = .online }
                    .keyboardShortcut("o", modifiers: [.command, .shift])
                Button("内置文章…") { workspace?.passageDialog = .builtIn }
                    .keyboardShortcut("o", modifiers: [.command, .option])
            }
            .disabled(workspace == nil)
        }

        CommandMenu("练习") {
            #if DEBUG
            Button("整理错题示例…") { workspace?.passageDialog = .mistakeReviewExample }
                .keyboardShortcut("m", modifiers: [.command, .shift])
                .disabled(workspace == nil)
            Divider()
            #endif
            // Shift-Return stays in TypingTextView so the IME can use it during composition.
            Button(workspace?.session.isPaused == true ? "继续" : "暂停") {
                if TypingTextView.isComposingInKeyWindow {
                    NSSound.beep()
                    return
                }
                workspace?.session.togglePause()
            }
            .disabled(workspace?.canTogglePause != true)
            Button("重打") { workspace?.restartAttempt() }
                .keyboardShortcut("r")
                .disabled(workspace == nil)
            Divider()
            Button("乱序") { workspace?.shufflePassage() }
                .disabled(workspace?.session.passage.canShuffle != true)
            Button("恢复原序") { workspace?.restoreOriginalOrder() }
                .disabled(workspace?.session.passage.isShuffled != true)
        }

        CommandGroup(after: .toolbar) {
            Button("放大字号") { workspace?.textSizeStep += 1 }
                .keyboardShortcut("+")
                .disabled(workspace == nil || textSizeStep >= sizeRange.upperBound)
            Button("缩小字号") { workspace?.textSizeStep -= 1 }
                .keyboardShortcut("-")
                .disabled(workspace == nil || textSizeStep <= sizeRange.lowerBound)
            Button("恢复默认字号") { workspace?.textSizeStep = 0 }
                .keyboardShortcut("0")
                .disabled(textSizeStep == 0)
        }

        CommandGroup(replacing: .help) {
            Link("使用说明", destination: projectURL.appending(path: "blob/main/README.md"))
            Link("反馈问题…", destination: projectURL.appending(path: "issues/new"))
        }
    }
}
#endif
