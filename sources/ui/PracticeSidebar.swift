#if os(macOS)
import SwiftUI

/// Keeps all destinations available when the sidebar is collapsed.
struct PracticeSidebar: View {
    let workspace: PracticeWorkspace
    @Binding var isExpanded: Bool
    let topMargin: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hoveredSection: PracticeSection?

    private static let iconWidth: CGFloat = 36
    private static let inset: CGFloat = 10

    /// Let the labels fit on small displays without increasing the minimum window size.
    static func width(isExpanded: Bool, windowWidth: CGFloat) -> CGFloat {
        guard isExpanded else { return iconWidth + 2 * inset }
        return min(156, (windowWidth / 6).rounded())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            destination(.practice, title: "跟打", icon: "keyboard")
                .keyboardShortcut("1")
            destination(.mistakeBook, title: "错题本", icon: "text.book.closed")
                .keyboardShortcut("2")
            destination(.history, title: "历史记录", icon: "clock")
                .keyboardShortcut("3")

            Spacer()

            let toggleTitle: LocalizedStringKey = isExpanded ? "收起侧边栏" : "展开侧边栏"
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                    isExpanded.toggle()
                }
            } label: {
                Label(toggleTitle, systemImage: "sidebar.left")
                    .labelStyle(.iconOnly)
                    .font(.system(size: 16))
                    .frame(width: Self.iconWidth, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .keyboardShortcut("s", modifiers: [.control, .command])
            .help(toggleTitle)
        }
        .padding(.horizontal, Self.inset)
        .padding(.top, topMargin)
        .padding(.bottom, 16)
        .background {
            // A full-height divider would cross the window controls in icon-only mode.
            HStack(spacing: 0) {
                Rectangle().fill(.regularMaterial)
                Divider()
            }
            .ignoresSafeArea()
            .opacity(isExpanded ? 1 : 0)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("侧边栏")
    }

    private func destination(_ section: PracticeSection, title: LocalizedStringKey, icon: String)
        -> some View
    {
        let isSelected = workspace.section == section
        return Button {
            if section != .practice, TypingTextView.isComposingInKeyWindow {
                NSSound.beep()
                return
            }
            workspace.selectSection(section)
        } label: {
            HStack(spacing: 2) {
                Image(systemName: icon)
                    .symbolVariant(isSelected ? .fill : .none)
                    .font(.system(size: 16))
                    .frame(width: Self.iconWidth)
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                if isExpanded {
                    Text(title)
                        .fontWeight(isSelected ? .semibold : .regular)
                        .fixedSize()
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
            .clipped()
            .background(
                isSelected
                    ? Color.accentColor.opacity(0.14)
                    : Color.primary.opacity(hoveredSection == section ? 0.06 : 0),
                in: RoundedRectangle(cornerRadius: 9)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hoveredSection = $0 ? section : nil }
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .help(title)
    }
}
#endif
