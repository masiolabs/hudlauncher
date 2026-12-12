import CoreGraphics

// MARK: - HUD layout
/// Pure geometry of the HUD panel: one column per section (Apps, Windows, Shortcuts, Shell), the section's label
/// above its rows (a section is one column however long it is), and a footer under the columns.
/// One pass places everything and the panel's size is taken from where that pass ended, so the size can never
/// disagree with the content.
///
/// Frames are in AppKit coordinates of the panel's content view (origin bottom-left).
struct HUDLayout {
    struct Section {
        /// Index of the section in the input the layout was built from.
        let index: Int
        /// The section's label, above its first column.
        let labelFrame: CGRect
        /// Every row of the section, in order, top to bottom.
        let itemFrames: [CGRect]
    }

    static let padding: CGFloat = 16
    static let labelHeight: CGFloat = 14
    /// From a label's bottom to its first row's top.
    static let labelGap: CGFloat = 6
    static let rowHeight: CGFloat = 28
    static let columnGap: CGFloat = 14
    /// From the lowest row's bottom to the line above the footer.
    static let footerGap: CGFloat = 10
    static let footerHeight: CGFloat = 32
    /// The width of the panel when no section has a command (only the footer shows).
    static let emptyWidth: CGFloat = 260

    let width: CGFloat
    let height: CGFloat
    let sections: [Section]
    /// The hairline above the footer, across the panel.
    let separatorFrame: CGRect
    let footerFrame: CGRect

    /// - Parameters:
    ///   - sections: each section's number of commands and the width of one of its columns, in display order; a
    ///     section with no commands is skipped.
    ///   - footerWidth: what the footer's content needs between the panel's paddings; a narrower panel is widened
    ///     to it (the columns stay on the left).
    init(sections input: [(count: Int, columnWidth: CGFloat)], footerWidth: CGFloat = 0) {
        typealias L = HUDLayout  // short name for the constants
        let shown = input.enumerated().filter { $0.element.count > 0 }
        let tallest = shown.map(\.element.count).max() ?? 0
        let rowsTop = L.padding + L.labelHeight + L.labelGap  // offset from the top
        let rowsBottom = rowsTop + CGFloat(tallest) * L.rowHeight

        // First pass in "offset from the top" coordinates: (top, x, width, height).
        struct Box { var top: CGFloat; var x: CGFloat; var w: CGFloat; var h: CGFloat }
        var placed: [(index: Int, label: Box, items: [Box])] = []
        var x = L.padding
        for (index, section) in shown {
            let label = Box(top: L.padding, x: x, w: section.columnWidth, h: L.labelHeight)
            let items = (0..<section.count).map { row in
                Box(top: rowsTop + CGFloat(row) * L.rowHeight, x: x, w: section.columnWidth, h: L.rowHeight)
            }
            placed.append((index, label, items))
            x += section.columnWidth + L.columnGap
        }
        let columnsWidth = placed.isEmpty ? L.emptyWidth : x - L.columnGap + L.padding
        let width = max(columnsWidth, footerWidth.rounded(.up) + 2 * L.padding)
        let separatorTop = (placed.isEmpty ? L.padding : rowsBottom + L.footerGap)
        let height = separatorTop + 1 + L.footerHeight
        self.width = width
        self.height = height

        func rect(_ b: Box) -> CGRect { CGRect(x: b.x, y: height - b.top - b.h, width: b.w, height: b.h) }
        self.sections = placed.map {
            Section(index: $0.index, labelFrame: rect($0.label), itemFrames: $0.items.map(rect))
        }
        self.separatorFrame = rect(Box(top: separatorTop, x: 0, w: width, h: 1))
        self.footerFrame = rect(Box(top: separatorTop + 1, x: L.padding, w: width - 2 * L.padding, h: L.footerHeight))
    }
}
