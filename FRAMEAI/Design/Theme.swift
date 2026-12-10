import SwiftUI

enum StudioTheme {
    static let accent = Color(red: 0.16, green: 0.18, blue: 0.22)
    static let secondaryText = Color.secondary
    static let cardBackground = Color(.secondarySystemBackground)
    static let cornerRadius: CGFloat = 16

    static func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(16)
            .background(cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }
}
