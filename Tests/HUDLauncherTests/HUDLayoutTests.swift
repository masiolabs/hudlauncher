import CoreGraphics
import Testing
@testable import HUDLauncherCore

/// HUD panel geometry: one column per section, the size comes from the same pass that places the content, so
/// nothing is cut off and nothing overlaps.
@Suite("HUD layout")
struct HUDLayoutTests {
    typealias L = HUDLayout

    func layout(_ counts: [Int], width: CGFloat = 150) -> HUDLayout {
        HUDLayout(sections: counts.map { (count: $0, columnWidth: width) })
    }

    func allFrames(_ l: HUDLayout) -> [CGRect] {
        l.sections.flatMap { [$0.labelFrame] + $0.itemFrames } + [l.separatorFrame, l.footerFrame]
    }

    @Test("four sections: four columns in order, each as tall as its rows, the panel as tall as the longest")
    func columnsPerSection() {
        let l = layout([8, 4, 4, 2])
        #expect(l.sections.map(\.index) == [0, 1, 2, 3])
        let xs = l.sections.map { $0.itemFrames[0].minX }
        #expect(xs == xs.sorted())
        #expect(xs[0] == L.padding)
        #expect(xs[1] == L.padding + 150 + L.columnGap)
        // Every column's first row sits on one line, under its label.
        let firstTops = Set(l.sections.map { $0.itemFrames[0].maxY })
        #expect(firstTops.count == 1)
        for s in l.sections { #expect(s.labelFrame.minY - s.itemFrames[0].maxY == L.labelGap) }
        // Rows are 28 pt, stacked without gaps.
        let apps = l.sections[0].itemFrames
        #expect(apps[0].height == L.rowHeight && apps[0].minY - apps[1].minY == L.rowHeight)
        // Height: padding + label + gap + 8 rows + footer gap + line + footer.
        #expect(l.height == L.padding + L.labelHeight + L.labelGap + 8 * L.rowHeight + L.footerGap + 1 + L.footerHeight)
        #expect(l.width == L.padding * 2 + 4 * 150 + 3 * L.columnGap)
    }

    @Test("a long section stays one column and the panel grows taller")
    func longSectionStaysOneColumn() {
        let l = layout([11, 3])
        let s = l.sections[0]
        #expect(s.itemFrames.count == 11)
        #expect(Set(s.itemFrames.map(\.minX)) == [L.padding])
        #expect(s.itemFrames[10].minY == s.itemFrames[0].minY - 10 * L.rowHeight)
        #expect(l.sections[1].itemFrames[0].minX == L.padding + 150 + L.columnGap)
        #expect(l.width == L.padding * 2 + 2 * 150 + L.columnGap)
        let rows = L.padding + L.labelHeight + L.labelGap + 11 * L.rowHeight
        #expect(l.height == rows + L.footerGap + 1 + L.footerHeight)
    }

    @Test("empty sections are skipped and the columns after them move left")
    func emptySectionsSkipped() {
        let l = layout([3, 0, 2, 0])
        #expect(l.sections.map(\.index) == [0, 2])
        #expect(l.sections[1].itemFrames[0].minX == L.padding + 150 + L.columnGap)
    }

    @Test("each section keeps its own column width")
    func ownWidths() {
        let l = HUDLayout(sections: [(count: 2, columnWidth: 120), (count: 1, columnWidth: 200)])
        #expect(l.sections[0].itemFrames[0].width == 120)
        #expect(l.sections[1].itemFrames[0].width == 200)
        #expect(l.width == L.padding * 2 + 120 + L.columnGap + 200)
    }

    @Test("nothing overlaps and everything is inside the panel, for many combinations")
    func nothingOverlaps() {
        for counts in [[9, 2, 7, 4], [1, 0, 0, 0], [0, 0, 0, 5], [20, 1, 6, 2], [12, 13, 0, 1]] {
            let l = layout(counts)
            let bounds = CGRect(x: 0, y: 0, width: l.width, height: l.height)
            let frames = allFrames(l)
            for f in frames { #expect(bounds.contains(f), "\(f) outside \(bounds) for \(counts)") }
            let boxes = l.sections.flatMap { $0.itemFrames + [$0.labelFrame] } + [l.footerFrame]
            for i in boxes.indices {
                for j in boxes.indices where j > i {
                    #expect(!boxes[i].intersects(boxes[j]), "\(boxes[i]) overlaps \(boxes[j]) for \(counts)")
                }
            }
            #expect(l.footerFrame.minY == 0)
        }
    }

    @Test("a panel narrower than its footer widens to fit it; a wider one keeps its width")
    func footerWidensANarrowPanel() {
        let narrow = HUDLayout(sections: [(count: 2, columnWidth: 120)], footerWidth: 230)
        #expect(narrow.width == 230 + 2 * L.padding)
        #expect(narrow.footerFrame.width == 230)
        // The column stays where it was, on the left.
        #expect(narrow.sections[0].itemFrames[0].minX == L.padding)
        #expect(narrow.sections[0].itemFrames[0].width == 120)
        let wide = HUDLayout(sections: [(count: 2, columnWidth: 150), (count: 1, columnWidth: 150)], footerWidth: 230)
        #expect(wide.width == L.padding * 2 + 2 * 150 + L.columnGap)
        // The height does not change with the footer's width.
        #expect(narrow.height == HUDLayout(sections: [(count: 2, columnWidth: 120)]).height)
    }

    @Test("no commands leaves only the footer")
    func noItemsLeavesOnlyTheFooter() {
        let l = layout([0, 0, 0, 0])
        #expect(l.sections.isEmpty)
        #expect(l.width == L.emptyWidth)
        #expect(l.height == L.padding + 1 + L.footerHeight)
    }

    @Test("column width: cap, icon and name fit, clamped to the limits")
    func columnWidth() {
        let w = HUDRowMetrics.columnWidth(capWidth: 24, nameWidth: 80)
        #expect(w == HUDRowMetrics.inset + 24 + 8 + 16 + 8 + 80 + HUDRowMetrics.trailing)
        #expect(HUDRowMetrics.columnWidth(capWidth: 24, nameWidth: 0) == HUDRowMetrics.minColumnWidth)
        #expect(HUDRowMetrics.columnWidth(capWidth: 24, nameWidth: 900) == HUDRowMetrics.maxColumnWidth)
    }
}
