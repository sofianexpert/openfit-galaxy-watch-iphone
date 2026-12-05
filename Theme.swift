import SwiftUI
import UIKit

extension Color {
    /// Page canvas: #F5F5F7 in light, #08080A in dark (design tokens).
    static let canvas = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 8 / 255, green: 8 / 255, blue: 10 / 255, alpha: 1)
            : UIColor(red: 245 / 255, green: 245 / 255, blue: 247 / 255, alpha: 1)
    })
    /// Cards and grouped rows: white in light, #1C1C1E in dark.
    static let surface = Color(uiColor: .secondarySystemGroupedBackground)
}

struct Surface: ViewModifier {
    var radius: CGFloat = 20
    func body(content: Content) -> some View {
        content
            .background(Color.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

extension View {
    func surface(radius: CGFloat = 20) -> some View { modifier(Surface(radius: radius)) }
}
