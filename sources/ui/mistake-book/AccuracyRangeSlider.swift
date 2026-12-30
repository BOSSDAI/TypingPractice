#if os(macOS)
import SwiftUI

/// Selects an inclusive percentage range. The adjacent number fields provide keyboard access.
struct AccuracyRangeSlider: View {
    @Binding var range: MistakeBookDraft.FilterRange
    @Environment(\.isEnabled) private var isEnabled
    @State private var dragStart: (isLower: Bool, offset: CGFloat)?
    private let diameter: CGFloat = 16

    var body: some View {
        GeometryReader { geometry in
            let width = max(1, geometry.size.width - diameter)
            let lower = width * CGFloat(range.minimum) / 100
            let upper = width * CGFloat(range.maximum ?? 100) / 100
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.12))
                    .frame(width: width, height: 5)
                    .offset(x: diameter / 2)
                Capsule().fill(.tint)
                    .frame(width: upper - lower, height: 5)
                    .offset(x: lower + diameter / 2)
                thumb.offset(x: lower)
                thumb.offset(x: upper)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(drag(width: width), including: isEnabled ? .all : .none)
        }
        .frame(height: 24)
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityHidden(true)
    }

    private var thumb: some View {
        Circle()
            .fill(.white)
            .overlay(Circle().strokeBorder(.black.opacity(0.12)))
            .frame(width: diameter, height: diameter)
            .shadow(color: .black.opacity(0.18), radius: 1.5, y: 1)
    }

    private func drag(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { gesture in
                let upper = range.maximum ?? 100
                if dragStart == nil {
                    let start = gesture.startLocation.x - diameter / 2
                    let lowerDistance = start - width * CGFloat(range.minimum) / 100
                    let upperDistance = start - width * CGFloat(upper) / 100
                    let isLower: Bool
                    if range.minimum == upper && abs(lowerDistance) <= diameter / 2 {
                        // A shared thumb opens in the direction of the first movement.
                        guard gesture.translation.width != 0 else { return }
                        isLower = gesture.translation.width < 0
                    } else {
                        isLower = abs(lowerDistance) < abs(upperDistance)
                    }
                    let distance = isLower ? lowerDistance : upperDistance
                    dragStart = (isLower, abs(distance) <= diameter / 2 ? distance : 0)
                }
                guard let dragStart else { return }
                let position = (gesture.location.x - diameter / 2 - dragStart.offset) / width
                let percent = min(100, max(0, Int((position * 100).rounded())))
                if dragStart.isLower {
                    range.minimum = min(percent, upper)
                } else {
                    let maximum = max(percent, range.minimum)
                    range.maximum = maximum == 100 ? nil : maximum
                }
            }
            .onEnded { _ in dragStart = nil }
    }
}
#endif
