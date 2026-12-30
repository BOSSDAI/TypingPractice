import SwiftUI

enum PassageDialog: Identifiable {
    case editor
    case online
    case builtIn
    case mistakeReview
    #if DEBUG
    case mistakeReviewExample
    #endif

    var id: Self { self }
}

extension EnvironmentValues {
    @Entry var passageDialog: Binding<PassageDialog?> = .constant(nil)
}

/// Presents one passage dialog per practice window without making the macOS window itself modal.
struct PassageDialogPresenter: ViewModifier {
    @Binding var selection: PassageDialog?
    let session: PracticeSession
    let onStartSession: (PracticeSession) -> Void

    func body(content: Content) -> some View {
        content
            #if os(macOS)
            .disabled(selection != nil)
            .allowsHitTesting(selection == nil)
            .accessibilityHidden(selection != nil)
            .overlay {
                if let selection {
                    Color.black.opacity(0.2)
                        .ignoresSafeArea()
                    dialog(selection)
                        .accessibilityAddTraits(.isModal)
                }
            }
            #else
            .sheet(item: $selection) { dialog($0) }
            #endif
            .environment(\.passageDialog, $selection)
    }

    @ViewBuilder
    private func dialog(_ selection: PassageDialog) -> some View {
        switch selection {
        case .editor:
            PassageEditorSheet { text in
                onStartSession(PracticeSession(passageText: text))
            }
        case .online:
            OnlinePassageSheet(currentPassageText: session.passage.originalText) { passage in
                onStartSession(PracticeSession(passage: passage))
            }
        case .builtIn:
            BuiltInPassageSheet { passage in
                onStartSession(PracticeSession(passage: passage))
            }
        case .mistakeReview:
            MistakeReviewSheet(session: session)
        #if DEBUG
        case .mistakeReviewExample:
            MistakeReviewExampleSheet()
        #endif
        }
    }
}
