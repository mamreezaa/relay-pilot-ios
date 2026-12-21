import SwiftUI

/// The share of tasks done: the count, the percentage and a bar. For reading only.
struct ProgressLine: View {
    let progress: TaskProgress

    var body: some View {
        VStack(spacing: Theme.Sizes.progressBarGap) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Sizes.progressTextGap) {
                Text(Copy.progressCount(done: progress.done, total: progress.total))
                    .font(Theme.Fonts.note.font)
                    .foregroundStyle(Theme.Colors.secondaryText.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(Copy.progressPercent(progress.percent))
                    .font(Theme.Fonts.smallButton.font)
                    .foregroundStyle(Theme.Colors.text.color)
                    .layoutPriority(1) // at large text sizes the count wraps first
            }
            .fixedSize(horizontal: false, vertical: true) // all lines of the texts, also when height is short
            bar
        }
        // One item in place of the texts. With .accessibilityElement(children: .ignore) on the stack itself,
        // UI tests still find the texts inside the item.
        .accessibilityRepresentation {
            Color.clear
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Copy.progressName)
                .accessibilityValue(Copy.progressValue(progress))
                .accessibilityIdentifier("progress-line")
        }
    }

    private var bar: some View {
        GeometryReader { bar in
            RoundedRectangle(cornerRadius: Theme.Sizes.progressBarCorner)
                .fill(Theme.Colors.accent.color)
                .frame(width: bar.size.width * CGFloat(progress.percent) / 100)
        }
        .frame(height: Theme.Sizes.progressBarHeight)
        .background(Theme.Colors.progressTrack.color)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Sizes.progressBarCorner))
    }
}
