import AppKit
import NotchPingCore

/// Sizes and shapes of the notch in each state.
extension NotchModel {
    // MARK: Layout

    /// Text width in the peek: body width minus margins.
    private var peekWidth: CGFloat { metrics.width + 190 }

    /// Height of the peek's text block, with the full text (cap: 2 title lines, 6 body lines).
    private func peekTextHeight(_ item: NotchItem) -> CGFloat {
        if let h = peekCache[item.id] { return h }
        let w = peekWidth - 46
        let t = TextMetrics.height(item.title, font: .systemFont(ofSize: 13, weight: .semibold), width: w, maxLines: 2)
        let b = TextMetrics.height(item.body, font: .systemFont(ofSize: 12), width: w, maxLines: 6)
        let h = t + (b > 0 ? 2 + b : 0)
        peekCache[item.id] = h
        return h
    }

    /// Height of a list row. Grows with the text; hidden in private mode.
    func rowHeight(_ item: NotchItem) -> CGFloat {
        if isHidden(item) { return Self.rowMinHeight }
        let bar: CGFloat = item.hasActionBar ? Self.actionBarHeight : 0
        if let h = rowCache[item.id] { return h + bar }
        let bodyW = metrics.width + 280
        let textColumn = bodyW - 28 - 20 - 30 - 10 - 18 - 10 - 8
        let t = TextMetrics.height(item.title, font: .systemFont(ofSize: 12.5, weight: .semibold), width: textColumn - 66, maxLines: 2)
        let b = TextMetrics.height(item.body, font: .systemFont(ofSize: 11.5), width: textColumn, maxLines: 6)
        let h = max(Self.rowMinHeight, ceil(20 + t + (b > 0 ? 1 + b : 0)))
        rowCache[item.id] = h
        return h + bar
    }

    private var listContentHeight: CGFloat {
        let hs = items.map(rowHeight)
        return hs.reduce(0, +) + CGFloat(max(0, hs.count - 1)) * Self.rowSpacing
    }

    var listScrolls: Bool { listContentHeight > Self.maxListHeight }

    var listHeight: CGFloat {
        guard !items.isEmpty else { return 44 }
        return min(listContentHeight, Self.maxListHeight)
    }

    /// Size of the black "body" (without the top corner curves) in each state.
    /// Each state's content is ALWAYS laid out at its final size; the container reveals it.
    func bodySize(for s: NotchState) -> CGSize {
        let m = metrics
        switch s {
        case .idle:
            if idleHasContent { return CGSize(width: m.width + 2 * idleEarWidth, height: m.height) }
            return CGSize(width: m.width - 4, height: m.height - 1)
        case .peek:
            let text = latest.map(peekTextHeight) ?? 0
            return CGSize(width: peekWidth, height: m.height + max(24, text + 16))
        case .expanded:
            return CGSize(width: m.width + 280, height: m.height + listHeight + 16)
        }
    }

    var bodySize: CGSize { bodySize(for: state) }

    var topRadius: CGFloat {
        switch state {
        case .idle: return idleHasContent ? 6 : 0
        case .peek: return 10
        case .expanded: return 14
        }
    }

    var bottomRadius: CGFloat {
        switch state {
        case .idle: return 10
        case .peek: return 20
        case .expanded: return 26
        }
    }

    /// The simulated notch (no physical notch) is only visible when there is something to show.
    var isVisible: Bool { metrics.isReal || state != .idle || idleHasContent }

    struct LayoutKey: Equatable {
        var state: NotchState
        var count: Int
        var unread: Bool
        var latestID: UUID?
        var privacy: Bool
        var revealed: Int
        var actionBars: Int
        var idleApps: Int
    }

    var layoutKey: LayoutKey {
        LayoutKey(
            state: state, count: items.count, unread: idleHasContent, latestID: latest?.id,
            privacy: privacyActive, revealed: revealed.count,
            actionBars: items.lazy.filter(\.hasActionBar).count, idleApps: idleApps.count)
    }

    /// Rectangle (in screen coordinates) occupied by the black body.
    func screenRect(inflated: Bool) -> CGRect {
        let s = bodySize
        let f = metrics.screenFrame
        let r = CGRect(x: f.midX - s.width / 2, y: f.maxY - s.height, width: s.width, height: s.height)
        guard inflated else { return r }
        // some margin on the sides/bottom and up to the top edge of the screen
        return CGRect(x: r.minX - 8, y: r.minY - 8, width: r.width + 16, height: r.height + 8 + 12)
    }

    /// Should the click land on our window or pass through to what is below?
    func capturesClicks(at screenPoint: CGPoint) -> Bool {
        state != .idle && screenRect(inflated: false).insetBy(dx: -10, dy: 0).contains(screenPoint)
    }
}
