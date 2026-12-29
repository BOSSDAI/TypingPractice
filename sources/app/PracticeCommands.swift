#if os(macOS)
import SwiftUI

/// Routes application menu commands to the frontmost practice window.
struct PracticeCommands: Commands {
    @FocusedValue(PracticeWorkspace.self) private var workspace

    private let projectURL = URL(string: "https://github.com/BOSSDAI/TypingPractice")!

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Divider()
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
            // Shift-Return stays in TypingTextView so the IME can use it during composition.
            Button(workspace?.session.isPaused == true ? "继续" : "暂停") {
                if let editor = NSApp.keyWindow?.firstResponder as? TypingTextView,
                    editor.hasMarkedText()
                {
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
            Button("选择统计数据…") { workspace?.showsMetricPicker = true }
                .disabled(workspace == nil)
        }

        CommandGroup(replacing: .help) {
            Link("使用说明", destination: projectURL.appending(path: "blob/main/README.md"))
            Link("反馈问题…", destination: projectURL.appending(path: "issues/new"))
        }
    }
}
#endif
