import SwiftUI

public enum NobuyomiSpacing {
    public static let xs: CGFloat = 4
    public static let sm: CGFloat = 8
    public static let md: CGFloat = 12
    public static let lg: CGFloat = 16
    public static let xl: CGFloat = 24
}

public enum NobuyomiCornerRadius {
    public static let small: CGFloat = 6
    public static let medium: CGFloat = 10
    public static let large: CGFloat = 14
    public static let pill: CGFloat = 99
}

public extension Font {
    static let nobuTitle = Font.title2.weight(.bold)
    static let nobuHeadline = Font.headline
    static let nobuBody = Font.subheadline
    static let nobuCaption = Font.caption.weight(.medium)
    static let nobuBadge = Font.caption2.weight(.bold)
}

public extension Color {
    static let nobuAccent = Color.accentColor
    /// Text and icons drawn on an accent fill: white on the deep light-mode mint,
    /// black on the pastel dark-mode mint.
    static let nobuOnAccent = Color("AccentForeground")
    static let nobuSecondaryText = Color(.secondaryLabel)
    static let nobuCardBackground = Color(.secondarySystemFill)
    static let nobuBadgeBackground = Color(.tertiarySystemFill)
}

public extension View {
    /// A filled accent button. Its label uses ``Color/nobuOnAccent`` because the system keeps it
    /// white, which is unreadable on the pastel dark-mode mint.
    func nobuProminentButtonStyle() -> some View {
        buttonStyle(.borderedProminent).foregroundStyle(Color.nobuOnAccent)
    }
}
