import Cocoa

// MARK: - Focus by direction
/// Focus the neighbouring window left / right / up / down. Rule:
/// only windows visible on screen take part, the nearest one straight that way (same row / column) wins, else the
/// nearest one that way diagonally, else nothing. Coordinates are top-left based, like CGWindowList and AX.
enum FocusDirection: String {
    case left, right, up, down
}

enum WindowFocus {
    /// A window as the selection sees it: its frame, front to back order given by the list it sits in.
    struct Candidate: Equatable {
        let frame: CGRect
        var center: CGPoint { CGPoint(x: frame.midX, y: frame.midY) }
    }

    /// How far (points) a window must overlap the current one across the direction to count as "straight that way".
    static let minOverlap: CGFloat = 20
    /// How far (points) a window's centre must lie that way to count at all.
    static let minAlong: CGFloat = 10

    /// The index in `windows` (front to back, the current window excluded) of the window to focus, or nil.
    static func pick(from current: CGRect, windows: [Candidate], direction: FocusDirection) -> Int? {
        // Visible = its centre is not covered by a window in front of it, the current (focused, in front) one
        // included.
        let visible = windows.indices.filter { i in
            !current.contains(windows[i].center) && !windows[..<i].contains { $0.frame.contains(windows[i].center) }
        }
        let c = CGPoint(x: current.midX, y: current.midY)
        func along(_ w: Candidate) -> (CGFloat, CGFloat) {
            let dx = w.center.x - c.x, dy = w.center.y - c.y
            switch direction {
            case .left: return (-dx, abs(dy))
            case .right: return (dx, abs(dy))
            case .up: return (-dy, abs(dx))
            case .down: return (dy, abs(dx))
            }
        }
        func overlapsAcross(_ r: CGRect) -> Bool {
            direction == .left || direction == .right
                ? min(r.maxY, current.maxY) - max(r.minY, current.minY) > minOverlap
                : min(r.maxX, current.maxX) - max(r.minX, current.minX) > minOverlap
        }
        // Ties go to the window nearer the front: the first one found keeps its place on equal scores.
        func best(_ score: (Candidate) -> CGFloat?) -> Int? {
            var found: (Int, CGFloat)?
            for i in visible { if let s = score(windows[i]), found == nil || s < found!.1 { found = (i, s) } }
            return found?.0
        }
        // 1. Straight that way: same row (left/right) or column (up/down).
        if let i = best({ w in
            let (a, x) = along(w)
            return a > minAlong && overlapsAcross(w.frame) ? a + 2 * x : nil
        }) {
            return i
        }
        // 2. Diagonally: only a window lying past the current window's edge that way (a full-height window has
        //    nothing above or below it), scored like KDE KWin's directional switch:
        //    distance + offset + offset^2 / distance.
        func pastTheEdge(_ p: CGPoint) -> Bool {
            switch direction {
            case .left: return p.x < current.minX
            case .right: return p.x > current.maxX
            case .up: return p.y < current.minY
            case .down: return p.y > current.maxY
            }
        }
        return best({ w in
            let (a, x) = along(w)
            return a > minAlong && pastTheEdge(w.center) ? a + x + x * x / a : nil
        })
    }
}
