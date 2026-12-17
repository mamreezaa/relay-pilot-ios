import SwiftUI

extension View {
    /// Makes a list row a part of a white card: the first row has the card's top corners, the last one its bottom corners.
    func cardRow(isFirst: Bool, isLast: Bool) -> some View {
        plainRow(background: CardPart(isFirst: isFirst, isLast: isLast))
    }

    /// Makes a list row that lies on the screen colour, between the cards.
    func screenRow() -> some View {
        plainRow(background: Color.clear)
    }

    /// A list row without the list's own insets, line and background.
    private func plainRow(background: some View) -> some View {
        listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(background)
    }
}

/// One row's part of a card, with a line to the row above it.
private struct CardPart: View {
    let isFirst: Bool
    let isLast: Bool

    var body: some View {
        let top = isFirst ? Theme.Sizes.cardCorner : 0
        let bottom = isLast ? Theme.Sizes.cardCorner : 0
        UnevenRoundedRectangle(
            topLeadingRadius: top, bottomLeadingRadius: bottom,
            bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous
        )
        .fill(Theme.Colors.card.color)
        .overlay(alignment: .top) {
            if !isFirst {
                Theme.Colors.divider.color.frame(height: Theme.Sizes.divider)
            }
        }
    }
}
