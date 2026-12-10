import Cocoa

// MARK: - Help layout manager
/// TextKit 1 layout manager of the Help text view: draws a key cap (rounded, bordered box) behind every run marked
/// `.helpKeyCap` and never breaks a line inside one, a chip behind inline code (`.helpCode`, short runs kept on one
/// line), and a rounded card behind each recipe (`.helpCard`). The text stays ordinary text, so it can be selected,
/// copied and found. Colours are dynamic colours, resolved when drawn, so caps, chips and cards follow light and dark.
final class HelpLayoutManager: NSLayoutManager, NSLayoutManagerDelegate {
    override init() {
        super.init()
        delegate = self
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        // Cards under the caps, both before the selection: super then draws it over them like over any text.
        for box in cardBoxes(forGlyphRange: glyphsToShow) {
            Self.drawCard(box.offsetBy(dx: origin.x, dy: origin.y))
        }
        for box in capBoxes(forGlyphRange: glyphsToShow) {
            Self.drawCap(box.offsetBy(dx: origin.x, dy: origin.y))
        }
        for box in codeBoxes(forGlyphRange: glyphsToShow) {
            Self.drawCode(box.offsetBy(dx: origin.x, dy: origin.y))
        }
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
    }

    /// The chips of the inline code runs within the glyphs, in text container coordinates: one per run and line
    /// fragment, around the piece's characters (spaces at its ends left out) with the chip's padding, from 1 pt above
    /// the font's ascender to 1 pt below its descender.
    func codeBoxes(forGlyphRange glyphs: NSRange) -> [NSRect] {
        guard let storage = textStorage else { return [] }
        let chars = characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let string = storage.string as NSString
        var boxes: [NSRect] = []
        storage.enumerateAttribute(.helpCode, in: chars) { value, range, _ in
            guard value != nil else { return }
            let runGlyphs = glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            enumerateLineFragments(forGlyphRange: runGlyphs) { rect, _, _, lineGlyphs, _ in
                let part = NSIntersectionRange(runGlyphs, lineGlyphs)
                guard part.length > 0 else { return }
                var piece = self.characterRange(forGlyphRange: part, actualGlyphRange: nil)
                while piece.length > 0, string.character(at: piece.location) == 0x20 {
                    piece = NSRange(location: piece.location + 1, length: piece.length - 1)
                }
                while piece.length > 0, string.character(at: NSMaxRange(piece) - 1) == 0x20 { piece.length -= 1 }
                guard piece.length > 0 else { return }
                let ink = self.glyphRange(forCharacterRange: piece, actualCharacterRange: nil)
                let font =
                    (storage.attribute(.font, at: piece.location, effectiveRange: nil) as? NSFont)
                    ?? HelpMarkdown.Code.font
                let first = self.location(forGlyphAt: ink.location)
                let lastGlyph = NSMaxRange(ink) - 1
                let inkEnd =
                    self.location(forGlyphAt: lastGlyph).x
                    + font.advancement(forCGGlyph: self.cgGlyph(at: lastGlyph)).width
                let pad = HelpMarkdown.Code.padding
                let vPad = HelpMarkdown.Code.verticalPadding
                let baseline = rect.minY + first.y
                // Flipped coordinates: the ascender is above (smaller y), the descender (negative) below.
                let top = baseline - font.ascender - vPad
                let bottom = baseline - font.descender + vPad
                boxes.append(
                    NSRect(
                        x: rect.minX + first.x - pad, y: top, width: inkEnd - first.x + 2 * pad, height: bottom - top))
            }
        }
        return boxes
    }

    /// The boxes of the caps within the glyphs, in text container coordinates: one per cap and line fragment.
    func capBoxes(forGlyphRange glyphs: NSRange) -> [NSRect] {
        guard let storage = textStorage else { return [] }
        let chars = characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        var boxes: [NSRect] = []
        storage.enumerateAttribute(.helpKeyCap, in: chars) { value, range, _ in
            guard value != nil else { return }
            let font =
                (storage.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont)
                ?? HelpMarkdown.Cap.font
            let capGlyphs = glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            enumerateLineFragments(forGlyphRange: capGlyphs) { rect, _, _, lineGlyphs, _ in
                let part = NSIntersectionRange(capGlyphs, lineGlyphs)
                guard part.length > 0 else { return }
                let first = self.location(forGlyphAt: part.location)
                let lastGlyph = NSMaxRange(part) - 1
                let inkEnd =
                    self.location(forGlyphAt: lastGlyph).x
                    + font.advancement(forCGGlyph: self.cgGlyph(at: lastGlyph)).width
                let pad = HelpMarkdown.Cap.padding
                let height = HelpMarkdown.Cap.height
                let baseline = rect.minY + first.y
                let midY = baseline - font.capHeight / 2
                boxes.append(
                    NSRect(
                        x: rect.minX + first.x - pad, y: midY - height / 2,
                        width: inkEnd - first.x + 2 * pad, height: height))
            }
        }
        return boxes
    }

    /// The boxes of the recipe cards that have glyphs among these, in text container coordinates: each the whole
    /// card (not only its part in the range), from its first to its last line, as wide as the text column, with the
    /// card's padding around the text (HelpMarkdown indents the card's text by it).
    func cardBoxes(forGlyphRange glyphs: NSRange) -> [NSRect] {
        guard let storage = textStorage, storage.length > 0 else { return [] }
        let chars = characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let all = NSRange(location: 0, length: storage.length)
        var boxes: [NSRect] = []
        var done = Set<Int>()
        storage.enumerateAttribute(.helpCard, in: chars) { value, range, _ in
            guard let id = value as? Int, !done.contains(id) else { return }
            done.insert(id)
            var card = NSRange()
            _ = storage.attribute(.helpCard, at: range.location, longestEffectiveRange: &card, in: all)
            let cardGlyphs = glyphRange(forCharacterRange: card, actualCharacterRange: nil)
            guard cardGlyphs.length > 0 else { return }
            let lineInset =
                textContainer(forGlyphAt: cardGlyphs.location, effectiveRange: nil)?.lineFragmentPadding ?? 0
            let line = lineFragmentRect(forGlyphAt: cardGlyphs.location, effectiveRange: nil)
            // Used rects leave out the paragraph spacing above the first line and below the last one.
            let top = lineFragmentUsedRect(forGlyphAt: cardGlyphs.location, effectiveRange: nil).minY
            let bottom = lineFragmentUsedRect(forGlyphAt: NSMaxRange(cardGlyphs) - 1, effectiveRange: nil).maxY
            let pad = HelpMarkdown.Card.padding
            boxes.append(
                NSRect(
                    x: line.minX + lineInset, y: top - pad,
                    width: line.width - 2 * lineInset, height: bottom - top + 2 * pad))
        }
        return boxes
    }

    /// A recipe card: 4% of the label colour, a hairline in the separator colour.
    private static func drawCard(_ box: NSRect) {
        let radius = HelpMarkdown.Card.radius
        let path = NSBezierPath(roundedRect: box.insetBy(dx: 0.25, dy: 0.25), xRadius: radius, yRadius: radius)
        NSColor.labelColor.withAlphaComponent(0.04).setFill()
        path.fill()
        path.lineWidth = 0.5
        NSColor.separatorColor.setStroke()
        path.stroke()
    }

    /// Fill: control background; border: 1 pt of the label colour at 22%, the bottom edge one step darker.
    private static func drawCap(_ box: NSRect) {
        let radius = HelpMarkdown.Cap.radius
        let outer = NSBezierPath(roundedRect: box, xRadius: radius, yRadius: radius)
        NSColor.labelColor.withAlphaComponent(0.22).setFill()
        outer.fill()
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: NSRect(x: box.minX, y: box.maxY - radius, width: box.width, height: radius)).addClip()
        NSColor.labelColor.withAlphaComponent(0.12).setFill()
        outer.fill()
        NSGraphicsContext.restoreGraphicsState()
        let inner = box.insetBy(dx: 1, dy: 1)
        KeyCapView.Style.systemFill.setFill()
        NSBezierPath(roundedRect: inner, xRadius: radius - 1, yRadius: radius - 1).fill()
    }

    /// An inline code chip: a borderless rounded box in the code fill (black 5% / white 7%, per appearance).
    private static func drawCode(_ box: NSRect) {
        let radius = HelpMarkdown.Code.radius
        HelpMarkdown.Code.fill.setFill()
        NSBezierPath(roundedRect: box, xRadius: radius, yRadius: radius).fill()
    }

    // MARK: - NSLayoutManagerDelegate
    /// No line break inside a cap: only before its first character. None inside a short code run either; a long one
    /// breaks only right after a "/" or a space.
    func layoutManager(_ manager: NSLayoutManager, shouldBreakLineByWordBeforeCharacterAt at: Int) -> Bool {
        guard let storage = manager.textStorage, at > 0, at < storage.length else { return true }
        var range = NSRange()
        if storage.attribute(.helpKeyCap, at: at, effectiveRange: &range) != nil { return range.location == at }
        let paragraph = (storage.string as NSString).paragraphRange(for: NSRange(location: at, length: 0))
        guard storage.attribute(.helpCode, at: at, longestEffectiveRange: &range, in: paragraph) != nil,
            range.location < at
        else { return true }
        guard range.length > HelpMarkdown.Code.unbreakableLength else { return false }
        let before = (storage.string as NSString).character(at: at - 1)
        return before == 0x2F || before == 0x20
    }
}
