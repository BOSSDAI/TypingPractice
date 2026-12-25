import SwiftUI

/// Fetches a preview without changing the current practice session.
struct OnlinePassageSheet: View {
    let onLoad: (Passage) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var state = LoadingState.loading
    @State private var retryCount = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("网络文章", systemImage: "globe")
                .font(.title2.bold())
                .foregroundStyle(.primary, Color.accentColor)
            Group {
                switch state {
                case .loading:
                    ProgressView("正在获取原文…")
                case .ready(let passage):
                    OnlinePassagePreview(passage: passage)
                case .unavailable:
                    Text("没有找到已确认可用的作品。")
                case .failed:
                    Text("暂时无法获取原文，请稍后重试。")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack {
                Button("取消", role: .cancel) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Spacer()
                if case .ready(let passage) = state {
                    Button("载入") {
                        onLoad(passage)
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                } else if case .failed = state {
                    Button("重试") {
                        state = .loading
                        retryCount += 1
                    }
                }
            }
        }
        .padding(24)
        #if os(macOS)
        .frame(minWidth: 420, idealWidth: 560, minHeight: 320, idealHeight: 380)
        #endif
        .task(id: retryCount) {
            await fetchPassage()
        }
    }

    // MARK: - Loading

    private enum LoadingState {
        case loading
        case ready(Passage)
        case unavailable
        case failed
    }

    /// Updates only the preview. Dismissing the sheet cancels the request without
    /// showing a failure or replacing the active practice session.
    private func fetchPassage() async {
        do {
            let passage = try await WikisourcePassageProvider().fetchPassage(in: .classicalProse)
            try Task.checkCancellation()
            state = passage.map(LoadingState.ready) ?? .unavailable
        } catch {
            if !Task.isCancelled {
                state = .failed
            }
        }
    }
}

private struct OnlinePassagePreview: View {
    let passage: Passage

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                if let title = passage.metadata?.title {
                    Text(title.simplifiedChinese)
                        .font(.headline)
                }
                if let author = passage.metadata?.author {
                    Text(author.simplifiedChinese)
                }
                Spacer()
                Text("\(passage.characterCount) 字")
                    .foregroundStyle(.secondary)
            }
            ScrollView {
                Text(passage.text)
                    .font(.title3)
                    .lineSpacing(5)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let metadata = passage.metadata {
                Link(metadata.attribution ?? String(localized: "查看原文"), destination: metadata.url)
                HStack {
                    Text(metadata.license)
                    if passage.wasConvertedToSimplifiedChinese {
                        Text("正文已转为简体中文")
                    }
                }
                .foregroundStyle(.secondary)
            }
        }
    }
}
