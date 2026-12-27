import SwiftUI

/// Shows a preview. The current exercise changes only when the user loads the passage.
struct OnlinePassageSheet: View {
    let onLoad: (Passage) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var picker: OnlinePassagePicker

    /// Opens the window with the saved filters and an empty preview history.
    ///
    /// - Parameter currentPassageText: The current practice text to skip when choosing a preview.
    /// - Parameter onLoad: Called only when the user confirms the preview.
    init(currentPassageText: String, onLoad: @escaping (Passage) -> Void) {
        self.onLoad = onLoad
        _picker = State(initialValue: OnlinePassagePicker(currentPassageText: currentPassageText))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Label("网络文章", systemImage: "globe")
                    .font(.title2.bold())
                    .foregroundStyle(.primary, Color.accentColor)
                Spacer()
                OnlinePassageCategoryButton(picker: picker)
            }
            OnlinePassageLength(picker: picker)
            OnlinePassagePreview(picker: picker)
            actions
        }
        .padding(24)
        #if os(macOS)
        .frame(minWidth: 490, idealWidth: 600, minHeight: 510, idealHeight: 560)
        #endif
        .task(id: picker.previewRequestID) {
            // Wait for the user to stop moving the slider before sending a request.
            do {
                try await Task.sleep(for: .milliseconds(250))
                await picker.loadPreview()
            } catch {
                return
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Button("取消", role: .cancel) {
                dismiss()
            }
            .keyboardShortcut(.cancelAction)
            Spacer()
            if picker.searchState == .noMatchYet {
                Button("继续查找", systemImage: "magnifyingglass") {
                    picker.requestAnotherPassage()
                }
            } else if picker.searchState == .failed {
                Button("重试", systemImage: "arrow.clockwise") {
                    picker.requestAnotherPassage()
                }
            } else {
                Button("换一段", systemImage: "arrow.triangle.2.circlepath") {
                    picker.requestAnotherPassage()
                }
                .disabled(picker.searchState != .foundMatch)
            }
            Button("载入") {
                guard let passage = picker.confirmPreview() else {
                    return
                }
                onLoad(passage)
                dismiss()
            }
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.borderedProminent)
            .disabled(picker.previewPassage == nil || picker.searchState == .searching)
        }
    }
}

private struct OnlinePassagePreview: View {
    let picker: OnlinePassagePicker

    var body: some View {
        Group {
            if let passage = picker.previewPassage {
                VStack(alignment: .leading, spacing: 8) {
                    previewHeader(for: passage)
                    Divider()
                    ScrollView {
                        Text(passage.text)
                            .font(.body)
                            .lineSpacing(4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .id(passage.text)
                    if picker.searchState == .searching {
                        ProgressView().controlSize(.small)
                    } else if picker.searchState == .noMatchYet {
                        Text("本次未找到新段落，可继续查找或载入当前预览。")
                    } else if picker.searchState == .exhausted {
                        Text("没有更多符合条件的段落，仍可载入当前预览。")
                            .foregroundStyle(.secondary)
                    } else if picker.searchState == .failed {
                        Text("获取新段落失败，已保留当前预览。")
                    } else if let category = passage.category,
                        !picker.selectedCategories.contains(category)
                    {
                        Text("所选类别本次未找到匹配的文章，已按相同字数从其他类别选文。")
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                PassagePreviewPlaceholder(picker: picker)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.08))
        }
    }

    private func previewHeader(for passage: Passage) -> some View {
        HStack {
            PassageSourceButton(passage: passage)
                .font(.headline)
            Spacer()
            HStack(spacing: 10) {
                if let category = passage.category {
                    Text(category.displayName)
                }
                Text("\(passage.characterCount) 字")
                    .monospacedDigit()
            }
            .foregroundStyle(.secondary)
            .fixedSize()
        }
    }
}

private struct PassagePreviewPlaceholder: View {
    let picker: OnlinePassagePicker

    var body: some View {
        VStack(spacing: 8) {
            if picker.selectedCategories.isEmpty {
                Text("请至少选择一个类别。")
            } else if picker.searchState == .searching {
                ProgressView("正在获取原文…")
            } else if picker.searchState == .noMatchYet {
                Text("本次未找到符合条件的文章，可继续查找。")
            } else if picker.searchState == .failed {
                Image(systemName: "wifi.exclamationmark").font(.title2)
                Text("暂时无法获取原文，请稍后重试。")
            } else {
                Image(systemName: "doc.text.magnifyingglass").font(.title2)
                Text("没有符合条件的文章").font(.headline)
                Text("试试其他字数区间。")
                    .foregroundStyle(.secondary)
                if picker.selectedCharacterLimit > 100 {
                    Button("试试 100 字") {
                        picker.selectLength(100)
                    }
                }
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#if DEBUG
extension OnlinePassageSheet {
    /// Uses a local picker in Xcode without starting a practice session.
    ///
    /// - Parameter previewPicker: The picker for this preview.
    fileprivate init(previewPicker: OnlinePassagePicker) {
        _picker = State(initialValue: previewPicker)
        onLoad = { _ in }
    }
}

#Preview("Online Passage") {
    if let sample = OnlinePassagePreviewData() {
        OnlinePassageSheet(previewPicker: sample.picker)
            .frame(width: 600, height: 600)
    }
}

#Preview("No Matching Passage") {
    if let sample = OnlinePassagePreviewData(characterLimit: 500) {
        OnlinePassageSheet(previewPicker: sample.picker)
            .frame(width: 600, height: 600)
    }
}
#endif
