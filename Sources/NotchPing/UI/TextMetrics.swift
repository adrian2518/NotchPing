import AppKit

/// Measures how much space a text takes, to size the notch to the full content.
enum TextMetrics {
    static func height(_ text: String, font: NSFont, width: CGFloat, maxLines: Int) -> CGFloat {
        guard !text.isEmpty, width > 10 else { return 0 }
        let lineHeight = ceil(NSLayoutManager().defaultLineHeight(for: font))
        let rect = (text as NSString).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font]
        )
        let lines = min(maxLines, max(1, Int((rect.height / lineHeight).rounded(.up))))
        return CGFloat(lines) * lineHeight + 1
    }
}
