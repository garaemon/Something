import SwiftUI

/// Shows a text in the largest font that fits the view, so that the user can
/// check the shape of a character that is hard to read at the normal size.
struct LargeTypeView: View {
    private static let padding: CGFloat = 16

    let text: String

    var body: some View {
        GeometryReader { geometry in
            let textArea = CGSize(
                width: max(0, geometry.size.width - Self.padding * 2),
                height: max(0, geometry.size.height - Self.padding * 2)
            )
            let fontSize = LargeTypeLayout.findFontSize(for: text, fitting: textArea)
            Text(text)
                .font(Font(LargeTypeLayout.makeFont(size: fontSize)))
                .multilineTextAlignment(.center)
                .frame(width: textArea.width, height: textArea.height)
                .padding(Self.padding)
        }
    }
}
