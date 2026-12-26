import SwiftUI

/// Unread notification count on the right side: colored dot + number (Dynamic Island style).
struct UnreadBadge: View {
    let count: Int
    var tint: Color = .notchAccent

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(tint).frame(width: 6, height: 6)
                .shadow(color: tint.opacity(0.8), radius: 3)
            Text(count > 9 ? "9+" : "\(count)")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.92))
                .monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(count) unread"))
    }
}

extension Color {
    /// NotchPing's light blue accent.
    static let notchAccent = Color(red: 0.25, green: 0.78, blue: 1.0)
}
