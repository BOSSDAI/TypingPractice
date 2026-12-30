import SwiftUI

/// Explains all four backgrounds, including results absent from this attempt.
struct PassageLegend: View {
    @Environment(\.colorScheme) private var colorScheme
    let counts: [PassageHighlight: Int]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(spacing: 20)
                .font(.subheadline)
            row(spacing: 10)
                .font(.caption)
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
                GridRow {
                    item(.correct)
                    item(.editedBeforeCommit)
                }
                GridRow {
                    item(.corrected)
                    item(.incorrect)
                }
            }
            .font(.caption)
        }
    }

    private func row(spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            ForEach(PassageHighlight.allCases, id: \.self) { highlight in
                item(highlight)
            }
        }
        .fixedSize()
    }

    private func item(_ highlight: PassageHighlight) -> some View {
        let highlighter = PassageHighlighter(colorScheme: colorScheme)
        let count = counts[highlight, default: 0]
        return HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(highlighter.color(for: highlight))
                .strokeBorder(.primary.opacity(0.12), lineWidth: 0.5)
                .frame(width: 11, height: 11)
                .accessibilityHidden(true)
            Text(highlight.title)
                .foregroundStyle(.primary.opacity(0.75))
            Text(count, format: .number)
                .monospacedDigit()
                .fontWeight(.semibold)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(highlight.title))
        .accessibilityValue(Text("\(count) 字"))
    }
}

#Preview("Passage Legend") {
    PassageLegend(counts: [.correct: 463, .editedBeforeCommit: 21, .corrected: 12, .incorrect: 4])
        .padding()
}
