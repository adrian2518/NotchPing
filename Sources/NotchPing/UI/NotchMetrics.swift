import AppKit

struct NotchMetrics: Equatable {
    var width: CGFloat
    var height: CGFloat
    var screenFrame: CGRect
    /// false when the screen has no physical notch (external monitor): we simulate it.
    var isReal: Bool

    /// Finds the screen with a notch (the MacBook's) and measures the actual cutout.
    @MainActor static func detect() -> NotchMetrics {
        let screen =
            NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 })
            ?? NSScreen.main
            ?? NSScreen.screens[0]

        if screen.safeAreaInsets.top > 0,
            let left = screen.auxiliaryTopLeftArea,
            let right = screen.auxiliaryTopRightArea
        {
            return NotchMetrics(
                width: screen.frame.width - left.width - right.width,
                height: screen.safeAreaInsets.top,
                screenFrame: screen.frame,
                isReal: true
            )
        }
        return NotchMetrics(width: 190, height: 32, screenFrame: screen.frame, isReal: false)
    }
}
