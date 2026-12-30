import SwiftUI

/// Uses the mistake book symbol with a plus badge in both the button and the review title.
struct MistakeReviewLabel: View {
    var body: some View {
        Label {
            Text("整理错题")
        } icon: {
            Image(systemName: "text.book.closed")
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "plus.circle.fill")
                        .background(.background, in: Circle().inset(by: -1))
                        .scaleEffect(0.62, anchor: .bottomTrailing)
                        .offset(x: 3, y: 1)
                }
                .padding(.trailing, 3)
                .accessibilityHidden(true)
        }
    }
}
