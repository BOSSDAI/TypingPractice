import SwiftUI

enum PassageDialog: Identifiable {
    case editor
    case online
    case builtIn
    case mistakeReview

    var id: Self { self }
}

extension EnvironmentValues {
    @Entry var passageDialog: Binding<PassageDialog?> = .constant(nil)
}

/// Presents one passage dialog per practice window without making the macOS window itself modal.
struct PassageDialogPresenter: ViewModifier {
    @Bindable var workspace: PracticeWorkspace

    func body(content: Content) -> some View {
        content
            #if os(macOS)
            .disabled(workspace.passageDialog != nil)
            .allowsHitTesting(workspace.passageDialog == nil)
            .accessibilityHidden(workspace.passageDialog != nil)
            .overlay {
                if let selection = workspace.passageDialog {
                    Color.black.opacity(0.2)
                        .ignoresSafeArea()
                    dialog(selection)
                        .accessibilityAddTraits(.isModal)
                }
            }
            #else
            .sheet(item: $workspace.passageDialog) { dialog($0) }
            #endif
            .environment(\.passageDialog, $workspace.passageDialog)
    }

    @ViewBuilder
    private func dialog(_ selection: PassageDialog) -> some View {
        switch selection {
        case .editor:
            PassageEditorSheet { text in
                workspace.startSession(PracticeSession(passageText: text))
            }
        case .online:
            let original = workspace.session.passage.originalText
            OnlinePassageSheet(currentPassageText: original) { passage in
                workspace.startSession(PracticeSession(passage: passage))
            }
        case .builtIn:
            BuiltInPassageSheet { passage in
                workspace.startSession(PracticeSession(passage: passage))
            }
        case .mistakeReview:
            if let draft = workspace.review {
                MistakeReviewSheet(draft: draft, onConfirm: workspace.confirmReview)
            }
        }
    }
}
