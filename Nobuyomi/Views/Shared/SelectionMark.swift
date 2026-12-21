import SwiftUI

/// The round mark on a cover while picking several, as in Photos: an empty ring, or a filled
/// check once picked.
struct SelectionMark: View {
    let isSelected: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(isSelected ? Color.nobuAccent : Color.black.opacity(0.25))
            Circle()
                .strokeBorder(.white, lineWidth: 2)
            if isSelected {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.nobuOnAccent)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(width: 24, height: 24)
        .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
        .animation(.snappy(duration: 0.2), value: isSelected)
        .accessibilityHidden(true)
    }
}
