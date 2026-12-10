import CoreGraphics

// MARK: - Window to the neighbouring display
/// Pure geometry of the "To display" commands. Coordinates are AX ones: top-left origin at the primary screen,
/// y growing down, so a screen above the primary one has negative y.
enum WindowDisplay {
    /// The screen a window is on: the one holding its centre, else the one it overlaps most; nil when none.
    static func screenIndex(of window: CGRect, screens: [CGRect]) -> Int? {
        let c = CGPoint(x: window.midX, y: window.midY)
        if let i = screens.firstIndex(where: { $0.contains(c) }) { return i }
        var best: (Int, CGFloat)?
        for (i, s) in screens.enumerated() {
            let r = s.intersection(window)
            let area = r.isNull ? 0 : r.width * r.height
            if area > 0, best == nil || area > best!.1 { best = (i, area) }
        }
        return best?.0
    }

    /// The index of the screen next to `screens[source]` that way, or nil. Screens lying past the source screen's
    /// edge that way take part; those side by side with it (overlapping it across the direction) come first; among
    /// them the one nearest to the window's centre wins.
    static func neighbor(of source: Int, window: CGRect, screens: [CGRect], direction: FocusDirection) -> Int? {
        let src = screens[source]
        // Tolerance for screens that overlap a little in the arrangement.
        let slack: CGFloat = 2
        func pastTheEdge(_ s: CGRect) -> Bool {
            switch direction {
            case .left: return s.maxX <= src.minX + slack
            case .right: return s.minX >= src.maxX - slack
            case .up: return s.maxY <= src.minY + slack
            case .down: return s.minY >= src.maxY - slack
            }
        }
        func sideBySide(_ s: CGRect) -> Bool {
            direction == .left || direction == .right
                ? min(s.maxY, src.maxY) > max(s.minY, src.minY)
                : min(s.maxX, src.maxX) > max(s.minX, src.minX)
        }
        let c = CGPoint(x: window.midX, y: window.midY)
        func distance(_ s: CGRect) -> CGFloat {
            let dx = max(s.minX - c.x, 0, c.x - s.maxX), dy = max(s.minY - c.y, 0, c.y - s.maxY)
            return (dx * dx + dy * dy).squareRoot()
        }
        let candidates = screens.indices.filter { $0 != source && pastTheEdge(screens[$0]) }
        let straight = candidates.filter { sideBySide(screens[$0]) }
        let pool = straight.isEmpty ? candidates : straight
        return pool.min { distance(screens[$0]) < distance(screens[$1]) }
    }

    /// `window`'s frame as fractions of `from` (a visible frame), applied to `to`: a half stays a half, a window
    /// filling the screen fills the new one, a floating window keeps its proportions. Kept wholly on `to`.
    static func mapped(_ window: CGRect, from: CGRect, to: CGRect) -> CGRect {
        let fx = (window.minX - from.minX) / from.width, fy = (window.minY - from.minY) / from.height
        let fw = window.width / from.width, fh = window.height / from.height
        let r = CGRect(
            x: (to.minX + fx * to.width).rounded(), y: (to.minY + fy * to.height).rounded(),
            width: (fw * to.width).rounded(), height: (fh * to.height).rounded())
        return kept(r, on: to)
    }

    /// `r` moved (and, when bigger than `area`, cut to it) so it lies wholly on `area`.
    static func kept(_ r: CGRect, on area: CGRect) -> CGRect {
        let w = min(r.width, area.width), h = min(r.height, area.height)
        let x = min(max(r.minX, area.minX), area.maxX - w), y = min(max(r.minY, area.minY), area.maxY - h)
        return CGRect(x: x, y: y, width: w, height: h)
    }

    /// Where a window that keeps its size goes (HUD Launcher's own fixed-size Settings): its centre at the mapped
    /// centre, kept on `to`.
    static func movedKeepingSize(_ window: CGRect, from: CGRect, to: CGRect) -> CGRect {
        let m = mapped(window, from: from, to: to)
        let r = CGRect(
            x: (m.midX - window.width / 2).rounded(), y: (m.midY - window.height / 2).rounded(),
            width: window.width, height: window.height)
        return CGRect(origin: kept(r, on: to).origin, size: window.size)
    }

    /// Where one of HUD Launcher's own windows opens: centred on the visible part of the screen holding `pointer`
    /// (the display the user works on), else of the first screen. Works in any one coordinate system.
    static func centered(_ size: CGSize, pointer: CGPoint, screens: [(frame: CGRect, visible: CGRect)]) -> CGRect? {
        guard let screen = screens.first(where: { $0.frame.contains(pointer) }) ?? screens.first else { return nil }
        let v = screen.visible
        let r = CGRect(
            x: (v.midX - size.width / 2).rounded(), y: (v.midY - size.height / 2).rounded(), width: size.width,
            height: size.height)
        return CGRect(origin: kept(r, on: v).origin, size: size)
    }
}
