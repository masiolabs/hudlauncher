import Cocoa

extension NSAttributedString.Key {
    /// Marks the text of a key cap (`<kbd>` in help.md); HelpLayoutManager draws the cap behind it.
    static let helpKeyCap = NSAttributedString.Key("HelpKeyCap")
    /// Marks the text of a recipe card (an Int, one per card); HelpLayoutManager draws the card behind it.
    static let helpCard = NSAttributedString.Key("HelpCard")
    /// Marks the text of inline `code`; HelpLayoutManager draws a chip behind it and keeps short runs on one line.
    static let helpCode = NSAttributedString.Key("HelpCode")
}

// MARK: - Help Markdown
/// Turns the Help text (Resources/help.md) into styled text for Settings' Help section. It knows the Markdown the
/// Help file uses, nothing more: headings (#, ##, ###), paragraphs, "-" and "1." lists, pipe tables, fenced code,
/// and inline `code`, <kbd>key caps</kbd>, **bold**, *italic* and [links](url). HTML comments (notes for whoever
/// edits the file) are dropped. A "## Contents" section (the list of links readers on GitHub get) is dropped too:
/// the Help section shows the contents in a rail beside the text. Each recipe (### in the Recipes section) is a card.
enum HelpMarkdown {
    struct Rendered {
        let text: NSAttributedString
        /// Heading anchor ("troubleshooting", as GitHub makes them) -> where the heading starts in `text`.
        let anchors: [String: Int]
        /// The second-level headings in order: the entries of the contents rail.
        var contents: [Heading] = []
    }

    struct Heading: Equatable {
        /// The heading as shown, markup removed.
        let title: String
        let anchor: String
        /// Where the heading starts in the rendered text.
        let location: Int

        /// The rail's shorter name: the title up to a colon or a comma ("Recipes: everyday pains, solved" ->
        /// "Recipes", "What can't be bound, and why" -> "What can't be bound").
        var railTitle: String {
            let cut = title.firstIndex { $0 == ":" || $0 == "," } ?? title.endIndex
            let short = title[..<cut].trimmingCharacters(in: .whitespaces)
            return short.isEmpty ? title : short
        }
    }

    /// Recipe card geometry (brand book: groups are rounded 8 pt with a 4% fill and a hairline).
    enum Card {
        static let padding: CGFloat = 12
        static let radius: CGFloat = 8
        /// Space between a card and the next block.
        static let gap: CGFloat = 12
    }

    static let bodySize: CGFloat = 13
    /// Body line height: 1.5 of the body size.
    static let bodyLineHeight: CGFloat = 20
    /// Space between blocks (paragraph, list, table, code block).
    static let blockSpacing: CGFloat = 12

    /// Key cap geometry (brand book: the key cap in system windows).
    enum Cap {
        static let fontSize: CGFloat = 11.5
        static let height: CGFloat = 18
        static let padding: CGFloat = 5
        static let radius: CGFloat = 5
        /// Room made beside a cap with kerning: its padding plus a 1 pt gap to the text around it.
        static let room: CGFloat = padding + 1
        static var font: NSFont { NSFont.systemFont(ofSize: fontSize, weight: .semibold) }
    }

    /// Inline code chip geometry: SF Mono a point smaller than the body, a borderless rounded box around the run's
    /// glyphs (not the whole line), 4 pt wider than the text on each side and 1 pt above and below it.
    enum Code {
        static let fontSize: CGFloat = 12
        static let padding: CGFloat = 4
        static let verticalPadding: CGFloat = 1
        static let radius: CGFloat = 4
        /// Room made beside a chip with kerning: its padding plus a 1 pt gap to the text around it.
        static let room: CGFloat = padding + 1
        /// A run this long or shorter never breaks over two lines; a longer one breaks only after "/" or at a space.
        static let unbreakableLength = 32
        static var font: NSFont { NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular) }
        /// Black 5% in light appearance, white 7% in dark, resolved when drawn.
        static let fill = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor.white.withAlphaComponent(0.07) : NSColor.black.withAlphaComponent(0.05)
        }
    }

    /// `textWidth`: the width the text is laid out in, when known; a table column is then never narrower than its
    /// longest code chip that may not break.
    static func render(_ markdown: String, textWidth: CGFloat? = nil) -> Rendered {
        let out = NSMutableAttributedString()
        var anchors: [String: Int] = [:]
        var contents: [Heading] = []
        let lines = stripComments(markdown).components(separatedBy: "\n")
        var paragraph: [String] = []
        var i = 0
        var last = Block.none
        var lastListItem: NSRange?
        var inRecipes = false
        var cardStart: Int?
        var cards = 0

        /// Starts a block of `kind`: a list that just ended gets its space after it, and a block that follows a
        /// table gets space before it (a table cell can't carry the space after the table). Returns that space.
        func begin(_ kind: Block) -> CGFloat {
            if last == .list, kind != .list, let item = lastListItem {
                setSpacingAfter(blockSpacing, in: item, of: out)
            }
            let before: CGFloat = last == .table ? blockSpacing : 0
            last = kind
            return before
        }

        func flushParagraph() {
            guard !paragraph.isEmpty else { return }
            let before = begin(.paragraph)
            append(inline(paragraph.joined(separator: " ")), style: bodyStyle(before: before), to: out)
            paragraph = []
        }

        /// Ends the open recipe card: everything since its heading becomes one card.
        func closeCard() {
            guard let start = cardStart else { return }
            cardStart = nil
            guard out.length > start else { return }
            cards += 1
            makeCard(NSRange(location: start, length: out.length - start), id: cards, in: out)
        }

        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                flushParagraph()
                var code: [String] = []
                i += 1
                while i < lines.count, !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    code.append(lines[i]); i += 1
                }
                i += 1  // the closing fence
                let before = begin(.code)
                append(codeBlock(code.joined(separator: "\n")), style: codeStyle(before: before), to: out)
                continue
            }
            if let (level, title) = heading(trimmed) {
                flushParagraph()
                if level <= 3 { closeCard() }
                let id = anchor(title)
                if level == 2, id == "contents" {
                    // The list of links is for readers on GitHub; here the rail shows the contents.
                    i += 1
                    while i < lines.count, (heading(lines[i].trimmingCharacters(in: .whitespaces))?.0 ?? 9) > 2 {
                        i += 1
                    }
                    continue
                }
                let before = begin(.heading)
                anchors[id] = out.length
                let text = headingText(title, level: level)
                if level == 2 {
                    inRecipes = id.hasPrefix("recipes")
                    contents.append(Heading(title: text.string, anchor: id, location: out.length))
                }
                if level == 3, inRecipes { cardStart = out.length }
                append(text, style: headingStyle(level: level, before: before), to: out)
                i += 1
                continue
            }
            if trimmed.hasPrefix("|") {
                flushParagraph()
                var rows: [[String]] = []
                while i < lines.count, lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("|") {
                    let cells = cells(lines[i])
                    if !cells.allSatisfy(isSeparatorCell) { rows.append(cells) }
                    i += 1
                }
                _ = begin(.table)
                appendTable(rows, textWidth: textWidth, to: out)
                continue
            }
            if let (marker, rest) = listItem(trimmed) {
                flushParagraph()
                let before = begin(.list)
                let item = NSMutableAttributedString(string: marker + "\t", attributes: bodyAttributes())
                item.append(inline(rest))
                let at = out.length
                append(item, style: listStyle(before: before), to: out)
                lastListItem = NSRange(location: at, length: out.length - at)
                i += 1
                continue
            }
            if trimmed.isEmpty { flushParagraph() } else { paragraph.append(trimmed) }
            i += 1
        }
        flushParagraph()
        closeCard()
        _ = begin(.none)
        return Rendered(text: out, anchors: anchors, contents: contents)
    }

    private enum Block { case none, heading, paragraph, list, table, code }

    // MARK: - Blocks
    static func stripComments(_ s: String) -> String {
        s.replacingOccurrences(of: "<!--[\\s\\S]*?-->", with: "", options: .regularExpression)
    }

    static func heading(_ line: String) -> (Int, String)? {
        let hashes = line.prefix { $0 == "#" }.count
        guard (1...4).contains(hashes), line.dropFirst(hashes).first == " " else { return nil }
        return (hashes, String(line.dropFirst(hashes + 1)).trimmingCharacters(in: .whitespaces))
    }

    /// The anchor GitHub gives a heading: lower case, punctuation dropped, spaces to "-".
    static func anchor(_ title: String) -> String {
        let plain = title.replacingOccurrences(of: "`", with: "").lowercased()
        let kept = plain.unicodeScalars.filter {
            CharacterSet.alphanumerics.contains($0) || $0 == " " || $0 == "-" || $0 == "_"
        }
        return String(String.UnicodeScalarView(kept)).replacingOccurrences(of: " ", with: "-")
    }

    private static func listItem(_ line: String) -> (String, String)? {
        if line.hasPrefix("- ") || line.hasPrefix("* ") { return ("•", String(line.dropFirst(2))) }
        let digits = line.prefix { $0.isNumber }
        if !digits.isEmpty, line.dropFirst(digits.count).hasPrefix(". ") {
            return ("\(digits).", String(line.dropFirst(digits.count + 2)))
        }
        return nil
    }

    private static func cells(_ line: String) -> [String] {
        var s = line.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("|") { s.removeFirst() }
        if s.hasSuffix("|") { s.removeLast() }
        return s.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func isSeparatorCell(_ cell: String) -> Bool {
        !cell.isEmpty && cell.allSatisfy { $0 == "-" || $0 == ":" }
    }

    /// A table without a grid: a line under the header row and under each row, no vertical lines; columns as wide
    /// as their longest body text, within 20-60% each.
    private static func appendTable(_ rows: [[String]], textWidth: CGFloat?, to out: NSMutableAttributedString) {
        guard let columns = rows.map(\.count).max(), columns > 0 else { return }
        let texts: [[NSMutableAttributedString]] = rows.enumerated().map { r, row in
            (0..<columns).map { c in
                let text = NSMutableAttributedString(attributedString: inline(c < row.count ? row[c] : ""))
                if r == 0 { styleHeaderCell(text) }
                padCaps(text)
                return text
            }
        }
        // Sized by the body rows: a long header ("Key in the HUD") over short keys wraps rather than widens.
        let sized = texts.count > 1 ? Array(texts.dropFirst()) : texts
        var widths = columnWidths(sized.map { $0.map { measure($0.string) } }, columns: columns)
        if let textWidth = textWidth, textWidth > 0 {
            // A column takes at least its widest unbreakable chip plus the cell padding, in percent of the table.
            let minimums = (0..<columns).map { c in
                let chip = texts.map { c < $0.count ? widestUnbreakableCode($0[c]) : 0 }.max() ?? 0
                return chip > 0 ? (chip + 2 * cellPadding + 2) / textWidth * 100 : 0
            }
            widths = fitMinimums(widths, minimums)
        }
        let table = NSTextTable()
        table.numberOfColumns = columns
        table.collapsesBorders = true
        table.layoutAlgorithm = .fixedLayoutAlgorithm
        table.setContentWidth(100, type: .percentageValueType)
        for (r, row) in texts.enumerated() {
            for (c, text) in row.enumerated() {
                let block = NSTextTableBlock(table: table, startingRow: r, rowSpan: 1, startingColumn: c, columnSpan: 1)
                block.setValue(widths[c], type: .percentageValueType, for: .width)
                block.setWidth(cellPadding, type: .absoluteValueType, for: .padding)
                block.setWidth(0, type: .absoluteValueType, for: .border)
                block.setWidth(r == 0 ? 1 : 0.5, type: .absoluteValueType, for: .border, edge: .maxY)
                block.setBorderColor(
                    r == 0 ? NSColor.labelColor.withAlphaComponent(0.25) : .separatorColor, for: .maxY)
                let style = NSMutableParagraphStyle()
                style.textBlocks = [block]
                style.minimumLineHeight = r == 0 ? 0 : bodyLineHeight
                text.append(NSAttributedString(string: "\n", attributes: bodyAttributes()))
                text.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: text.length))
                out.append(text)
            }
        }
    }

    /// Space inside a table cell, on each side.
    private static let cellPadding: CGFloat = 7

    /// The widest code piece in `text` that may not break (a run up to Code.unbreakableLength, else its longest
    /// piece between "/" and space break points), with the chip's padding, in points.
    static func widestUnbreakableCode(_ text: NSAttributedString) -> CGFloat {
        var widest: CGFloat = 0
        let attributes: [NSAttributedString.Key: Any] = [.font: Code.font]
        text.enumerateAttribute(.helpCode, in: NSRange(location: 0, length: text.length)) { value, range, _ in
            guard value != nil else { return }
            let run = (text.string as NSString).substring(with: range)
            var pieces = [run]
            if run.count > Code.unbreakableLength {
                pieces = []
                var piece = ""
                for ch in run {
                    piece.append(ch)
                    if ch == "/" || ch == " " { pieces.append(piece); piece = "" }
                }
                pieces.append(piece)
            }
            for piece in pieces {
                let w = (piece as NSString).size(withAttributes: attributes).width
                widest = max(widest, ceil(w) + 2 * Code.padding)
            }
        }
        return widest
    }

    /// `widths` (percent, summing to the table's room) raised to `minimums` where they fall short, the difference
    /// taken from the other columns in proportion to what they have above their own minimum.
    static func fitMinimums(_ widths: [CGFloat], _ minimums: [CGFloat]) -> [CGFloat] {
        var out = widths
        let short = widths.indices.filter { minimums[$0] > widths[$0] }
        guard !short.isEmpty else { return widths }
        var need: CGFloat = 0
        for i in short {
            need += minimums[i] - widths[i]
            out[i] = minimums[i]
        }
        let donors = widths.indices.filter { !short.contains($0) }
        let spare = donors.map { max(0, widths[$0] - max(minimums[$0], 15)) }
        let total = spare.reduce(0, +)
        guard total > 0 else { return widths }
        let take = min(need, total)
        for (k, i) in donors.enumerated() { out[i] -= spare[k] / total * take }
        if take < need {  // not enough room: share what there is
            let scale = (widths.reduce(0, +) - donors.map { out[$0] }.reduce(0, +)) / short.map { out[$0] }.reduce(0, +)
            for i in short { out[i] *= scale }
        }
        return out
    }

    /// How much room a cell's text asks for: its length, but at least four times its longest word, so a column of
    /// short cells with a long path ("~/.hudlauncher.json") still gets the path on one line.
    static func measure(_ text: String) -> Int {
        let longestWord = text.split(whereSeparator: { $0 == " " }).map(\.count).max() ?? 0
        return max(text.count, 4 * longestWord)
    }

    /// Column widths in percent of the table: each column's share of the longest text per column, clamped to
    /// 20-60%, then scaled to fill the table less the cell padding (about 3% per column).
    static func columnWidths(_ lengths: [[Int]], columns: Int) -> [CGFloat] {
        let longest = (0..<columns).map { c in
            CGFloat(max(1, lengths.map { c < $0.count ? $0[c] : 0 }.max() ?? 1))
        }
        let total = longest.reduce(0, +)
        let clamped = longest.map { min(60, max(20, $0 / total * 100)) }
        let room = 100 - 3 * CGFloat(columns)
        let sum = clamped.reduce(0, +)
        return clamped.map { $0 / sum * room }
    }

    /// Header cells: small upper-case semibold text in the secondary label colour.
    private static func styleHeaderCell(_ text: NSMutableAttributedString) {
        let upper = text.string.uppercased()
        if (upper as NSString).length == text.length {
            text.replaceCharacters(in: NSRange(location: 0, length: text.length), with: upper)
        }
        let all = NSRange(location: 0, length: text.length)
        text.addAttribute(.font, value: NSFont.systemFont(ofSize: 11, weight: .semibold), range: all)
        text.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: all)
        text.addAttribute(.kern, value: 0.5, range: all)
    }

    private static func append(_ text: NSAttributedString, style: NSParagraphStyle, to out: NSMutableAttributedString) {
        let block = NSMutableAttributedString(attributedString: text)
        padCaps(block)
        block.append(NSAttributedString(string: "\n", attributes: bodyAttributes()))
        block.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: block.length))
        out.append(block)
    }

    /// Makes the paragraphs in `range` one card: marked `.helpCard` = id, indented by the card's padding on both
    /// sides, with the padding above the first paragraph and the padding plus the gap below the last one.
    private static func makeCard(_ range: NSRange, id: Int, in text: NSMutableAttributedString) {
        let string = text.string as NSString
        var at = range.location
        while at < NSMaxRange(range) {
            let paragraph = string.paragraphRange(for: NSRange(location: at, length: 0))
            let style =
                (text.attribute(.paragraphStyle, at: paragraph.location, effectiveRange: nil) as? NSParagraphStyle)
                ?? NSParagraphStyle.default
            if let p = style.mutableCopy() as? NSMutableParagraphStyle {
                p.firstLineHeadIndent += Card.padding
                p.headIndent += Card.padding
                p.tailIndent = -Card.padding
                p.tabStops = p.tabStops.map {
                    NSTextTab(textAlignment: $0.alignment, location: $0.location + Card.padding, options: $0.options)
                }
                if paragraph.location == range.location { p.paragraphSpacingBefore = Card.padding }
                if NSMaxRange(paragraph) >= NSMaxRange(range) { p.paragraphSpacing = Card.padding + Card.gap }
                text.addAttribute(.paragraphStyle, value: p, range: paragraph)
            }
            at = NSMaxRange(paragraph)
        }
        text.addAttribute(.helpCard, value: id, range: range)
    }

    private static func setSpacingAfter(_ space: CGFloat, in range: NSRange, of text: NSMutableAttributedString) {
        guard let style = text.attribute(.paragraphStyle, at: range.location, effectiveRange: nil) as? NSParagraphStyle,
            let copy = style.mutableCopy() as? NSMutableParagraphStyle
        else { return }
        copy.paragraphSpacing = max(copy.paragraphSpacing, space)
        text.addAttribute(.paragraphStyle, value: copy, range: range)
    }

    /// Makes room for each cap's box and each code chip: kerning after the character before the run and after the
    /// run's last character.
    static func padCaps(_ text: NSMutableAttributedString) {
        let all = NSRange(location: 0, length: text.length)
        let string = text.string as NSString
        for (key, room) in [(NSAttributedString.Key.helpKeyCap, Cap.room), (.helpCode, Code.room)] {
            text.enumerateAttribute(key, in: all) { value, range, _ in
                guard value != nil, range.length > 0 else { return }
                text.addAttribute(.kern, value: room, range: NSRange(location: NSMaxRange(range) - 1, length: 1))
                let before = range.location - 1
                if before >= 0, string.character(at: before) != 0x0A {
                    text.addAttribute(.kern, value: room, range: NSRange(location: before, length: 1))
                }
            }
        }
    }

    // MARK: - Inline
    /// `code`, <kbd>key</kbd>, **bold**, *italic* and [text](url) inside a line; everything else as plain text.
    static func inline(_ s: String) -> NSAttributedString {
        let out = NSMutableAttributedString()
        var plain = ""
        var rest = Substring(s)
        func flushPlain() {
            if !plain.isEmpty { out.append(NSAttributedString(string: plain, attributes: bodyAttributes())) }
            plain = ""
        }
        while let ch = rest.first {
            if ch == "`", let end = rest.dropFirst().firstIndex(of: "`") {
                flushPlain()
                out.append(
                    NSAttributedString(
                        string: String(rest[rest.index(after: rest.startIndex)..<end]),
                        attributes: codeAttributes()))
                rest = rest[rest.index(after: end)...]
            } else if rest.hasPrefix("<kbd>"), let end = rest.range(of: "</kbd>") {
                flushPlain()
                out.append(keyCap(String(rest[rest.index(rest.startIndex, offsetBy: 5)..<end.lowerBound])))
                rest = rest[end.upperBound...]
            } else if rest.hasPrefix("**"), let end = rest.dropFirst(2).range(of: "**") {
                flushPlain()
                let inner = inline(String(rest[rest.index(rest.startIndex, offsetBy: 2)..<end.lowerBound]))
                let bold = NSMutableAttributedString(attributedString: inner)
                bold.applyFontTraits(.boldFontMask, range: NSRange(location: 0, length: bold.length))
                out.append(bold)
                rest = rest[end.upperBound...]
            } else if ch == "*", rest.dropFirst().first.map({ !$0.isWhitespace && $0 != "*" }) == true,
                let end = rest.dropFirst().firstIndex(of: "*")
            {
                flushPlain()
                let inner = inline(String(rest[rest.index(after: rest.startIndex)..<end]))
                let italic = NSMutableAttributedString(attributedString: inner)
                italic.applyFontTraits(.italicFontMask, range: NSRange(location: 0, length: italic.length))
                out.append(italic)
                rest = rest[rest.index(after: end)...]
            } else if ch == "[", let close = rest.range(of: "]("),
                let end = rest[close.upperBound...].firstIndex(of: ")")
            {
                flushPlain()
                let label = inline(String(rest[rest.index(after: rest.startIndex)..<close.lowerBound]))
                let target = String(rest[close.upperBound..<end])
                let link = NSMutableAttributedString(attributedString: label)
                link.addAttribute(.link, value: target, range: NSRange(location: 0, length: link.length))
                out.append(link)
                rest = rest[rest.index(after: end)...]
            } else {
                plain.append(ch)
                rest = rest.dropFirst()
            }
        }
        flushPlain()
        return out
    }

    /// A key cap's text: the key as written, its spaces made non-breaking, marked for HelpLayoutManager.
    static func keyCap(_ key: String) -> NSAttributedString {
        let text = key.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "\u{00A0}")
        return NSAttributedString(
            string: text,
            attributes: [.font: Cap.font, .foregroundColor: NSColor.labelColor, .helpKeyCap: true])
    }

    // MARK: - Styles
    static func bodyAttributes() -> [NSAttributedString.Key: Any] {
        [.font: NSFont.systemFont(ofSize: bodySize), .foregroundColor: NSColor.labelColor]
    }

    /// Inline code: no background colour (that would fill the whole line height); HelpLayoutManager draws a chip.
    private static func codeAttributes() -> [NSAttributedString.Key: Any] {
        [.font: Code.font, .foregroundColor: NSColor.labelColor, .helpCode: true]
    }

    private static func headingText(_ title: String, level: Int) -> NSAttributedString {
        let sizes: [CGFloat] = [20, 16, 13, 13]
        let text = NSMutableAttributedString(attributedString: inline(title))
        let range = NSRange(location: 0, length: text.length)
        text.addAttribute(.font, value: NSFont.systemFont(ofSize: sizes[level - 1], weight: .bold), range: range)
        return text
    }

    private static func codeBlock(_ code: String) -> NSAttributedString {
        NSAttributedString(
            string: code,
            attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: bodySize - 1, weight: .regular),
                .foregroundColor: NSColor.labelColor,
            ])
    }

    private static func bodyStyle(before: CGFloat) -> NSParagraphStyle {
        let p = NSMutableParagraphStyle()
        p.minimumLineHeight = bodyLineHeight
        p.paragraphSpacing = blockSpacing
        p.paragraphSpacingBefore = before
        return p
    }

    private static func headingStyle(level: Int, before: CGFloat) -> NSParagraphStyle {
        let p = NSMutableParagraphStyle()
        let own: CGFloat = [0, 26, 16, 12][level - 1]
        p.paragraphSpacingBefore = max(own, before)
        p.paragraphSpacing = level == 1 ? 10 : 8
        return p
    }

    /// List items sit close together; the last one of a list gets the block spacing (see render).
    private static func listStyle(before: CGFloat) -> NSParagraphStyle {
        let p = NSMutableParagraphStyle()
        p.tabStops = [NSTextTab(textAlignment: .left, location: 22)]
        p.defaultTabInterval = 22
        p.firstLineHeadIndent = 6
        p.headIndent = 22
        p.minimumLineHeight = bodyLineHeight
        p.paragraphSpacing = 4
        p.paragraphSpacingBefore = before
        return p
    }

    /// A code block: one tinted box with padding, its lines close together, space after the box.
    private static func codeStyle(before: CGFloat) -> NSParagraphStyle {
        let block = NSTextBlock()
        block.setContentWidth(100, type: .percentageValueType)
        block.backgroundColor = NSColor.quaternaryLabelColor.withAlphaComponent(0.12)
        block.setWidth(8, type: .absoluteValueType, for: .padding)
        block.setWidth(blockSpacing, type: .absoluteValueType, for: .margin, edge: .maxY)
        block.setWidth(before, type: .absoluteValueType, for: .margin, edge: .minY)
        let p = NSMutableParagraphStyle()
        p.textBlocks = [block]
        p.minimumLineHeight = 17
        return p
    }
}
