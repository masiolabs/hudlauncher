import Cocoa
import Testing
@testable import HUDLauncherCore

/// The Help text renderer: the Markdown that Resources/help.md uses comes out as styled text.
@Suite("Help Markdown")
struct HelpMarkdownTests {
    static let sample = """
        # HUD Launcher Help

        Intro with **bold** and `opt+S`, see [Concepts](#concepts).
        Second line of the same paragraph.

        ## Concepts

        | Term | What it is |
        | --- | --- |
        | **Trigger** | A key combo. |

        - first item
        - second [web](https://example.com)
        1. numbered

        ```
        { "key": "t" }
        ```

        ## What can't be bound, and why
        """

    func attribute(_ key: NSAttributedString.Key, in text: NSAttributedString, at needle: String) -> Any? {
        let range = (text.string as NSString).range(of: needle)
        guard range.location != NSNotFound else { return nil }
        return text.attribute(key, at: range.location, effectiveRange: nil)
    }

    @Test func rendersBlocks() {
        let r = HelpMarkdown.render(Self.sample)
        let s = r.text.string
        #expect(s.contains("HUD Launcher Help\n"))
        #expect(s.contains("Intro with bold and opt+S, see Concepts. Second line of the same paragraph."))
        #expect(!s.contains("**") && !s.contains("`") && !s.contains("|") && !s.contains("---"))
        #expect(s.contains("•\tfirst item"))
        #expect(s.contains("1.\tnumbered"))
        #expect(s.contains("Trigger") && s.contains("A key combo."))
        #expect(s.contains("{ \"key\": \"t\" }"))
        #expect(attribute(.link, in: r.text, at: "Concepts.") as? String == "#concepts")
        #expect(attribute(.link, in: r.text, at: "web") as? String == "https://example.com")
        let bold = attribute(.font, in: r.text, at: "bold") as? NSFont
        #expect(bold?.fontDescriptor.symbolicTraits.contains(.bold) == true)
        let code = attribute(.font, in: r.text, at: "opt+S") as? NSFont
        #expect(code?.isFixedPitch == true)
        let style = attribute(.paragraphStyle, in: r.text, at: "A key combo.") as? NSParagraphStyle
        #expect(style?.textBlocks.first is NSTextTableBlock)
        #expect(r.anchors["concepts"] != nil)
        #expect(r.anchors["what-cant-be-bound-and-why"] != nil)
        let at = r.anchors["concepts"] ?? 0
        #expect((s as NSString).substring(from: at).hasPrefix("Concepts\n"))
    }

    @Test func rendersItalic() {
        let r = HelpMarkdown.render("Secure Input on – likely *app*: blocked, 2 * 3")
        #expect(r.text.string.contains("likely app: blocked, 2 * 3"))
        let font = attribute(.font, in: r.text, at: "app:") as? NSFont
        #expect(font?.fontDescriptor.symbolicTraits.contains(.italic) == true)
    }

    @Test func dropsComments() {
        let r = HelpMarkdown.render("Text <!-- a note\nover two lines --> after.\n\n<!-- alone -->\nNext.")
        #expect(!r.text.string.contains("<!--"))
        #expect(!r.text.string.contains("note"))
        #expect(r.text.string.contains("Text  after."))
    }

    static func bundledHelp() throws -> String {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Resources/help.md")
        return try String(contentsOf: url, encoding: .utf8)
    }

    @Test func kbdIsACap() {
        let r = HelpMarkdown.render("Press <kbd>⌥S</kbd> (opt+S), <kbd>Mouse 4</kbd> or run `brew update`.")
        let s = r.text.string
        #expect(!s.contains("<kbd>") && !s.contains("</kbd>"))
        #expect(s.contains("Press ⌥S (opt+S)"))
        #expect(attribute(.helpKeyCap, in: r.text, at: "⌥S") != nil)
        #expect(attribute(.helpKeyCap, in: r.text, at: "(opt+S)") == nil)
        let code = attribute(.font, in: r.text, at: "brew update") as? NSFont
        #expect(code?.isFixedPitch == true)
        #expect(attribute(.helpKeyCap, in: r.text, at: "brew update") == nil)
        let cap = attribute(.font, in: r.text, at: "⌥S") as? NSFont
        #expect(cap?.isFixedPitch == false)
        // No breakable space inside a cap.
        var caps: [String] = []
        r.text.enumerateAttribute(.helpKeyCap, in: NSRange(location: 0, length: r.text.length)) { value, range, _ in
            if value != nil { caps.append((s as NSString).substring(with: range)) }
        }
        #expect(caps == ["⌥S", "Mouse\u{00A0}4"])
        #expect(caps.allSatisfy { !$0.contains(" ") })
    }

    @Test func capStaysOnOneLine() {
        let text = String(repeating: "word ", count: 40) + "<kbd>⇧⌘4</kbd> and <kbd>Mouse 4</kbd> again"
        let storage = NSTextStorage(
            attributedString: HelpMarkdown.render(
                Array(repeating: text, count: 6)
                    .joined(separator: " ")
            ).text)
        let layout = HelpLayoutManager()
        storage.addLayoutManager(layout)
        for width in stride(from: 90, through: 400, by: 7) {
            let container = NSTextContainer(size: NSSize(width: CGFloat(width), height: .greatestFiniteMagnitude))
            layout.addTextContainer(container)
            layout.ensureLayout(for: container)
            let all = layout.glyphRange(for: container)
            // One box per cap: no cap is split over two line fragments.
            #expect(layout.capBoxes(forGlyphRange: all).count == 12, "width \(width)")
            layout.removeTextContainer(at: 0)
        }
    }

    /// Inline code is a chip: a run of up to 32 characters never breaks over two lines; a longer one breaks only
    /// right after a "/" or at a space, and each line piece gets its own chip, as tall as the glyphs, not the line.
    @Test func codeChipBreaks() {
        let path = "~/Library/Application/Support/HUDLauncher/profiles/work/x.json"
        #expect(path.count >= 60)
        let words = String(repeating: "word ", count: 9)
        let paragraph = (0..<6).map { "\(String(words.prefix(5 * ($0 + 1)))) run `open -a <name>` then `\(path)` ok" }
            .joined(separator: " ")
        let r = HelpMarkdown.render(paragraph)
        let s = r.text.string as NSString
        #expect(attribute(.backgroundColor, in: r.text, at: "open -a") == nil)
        let font = attribute(.font, in: r.text, at: "open -a") as? NSFont
        #expect(font?.isFixedPitch == true && font?.pointSize == HelpMarkdown.Code.fontSize)
        var runs: [NSRange] = []
        r.text.enumerateAttribute(.helpCode, in: NSRange(location: 0, length: r.text.length)) { value, range, _ in
            if value != nil { runs.append(range) }
        }
        #expect(runs.count == 12)
        let storage = NSTextStorage(attributedString: r.text)
        let layout = HelpLayoutManager()
        storage.addLayoutManager(layout)
        var pathBroke = false
        for width in stride(from: 260, through: 620, by: 9) {
            let container = NSTextContainer(size: NSSize(width: CGFloat(width), height: .greatestFiniteMagnitude))
            layout.addTextContainer(container)
            layout.ensureLayout(for: container)
            var lineStarts: [Int] = []
            var lineHeight: CGFloat = .greatestFiniteMagnitude
            layout.enumerateLineFragments(forGlyphRange: layout.glyphRange(for: container)) { rect, _, _, glyphs, _ in
                lineStarts.append(layout.characterIndexForGlyph(at: glyphs.location))
                lineHeight = min(lineHeight, rect.height)
            }
            var pieces = 0
            for run in runs {
                let inside = lineStarts.filter { $0 > run.location && $0 < NSMaxRange(run) }
                pieces += inside.count + 1
                if run.length <= 32 {
                    #expect(inside.isEmpty, "width \(width): \(s.substring(with: run)) broke")
                } else {
                    pathBroke = pathBroke || !inside.isEmpty
                    for at in inside {
                        let before = s.substring(with: NSRange(location: at - 1, length: 1))
                        #expect(before == "/", "width \(width): broke after \(before)")
                    }
                }
            }
            let boxes = layout.codeBoxes(forGlyphRange: layout.glyphRange(for: container))
            #expect(boxes.count == pieces, "width \(width)")
            for box in boxes {
                #expect(box.height < lineHeight, "width \(width): a chip as tall as the line")
                #expect(box.minX >= -HelpMarkdown.Code.padding, "width \(width)")
            }
            layout.removeTextContainer(at: 0)
        }
        #expect(pathBroke, "the long path never had to break")
    }

    @Test func blocksHaveSpace() {
        let r = HelpMarkdown.render("| Key | Command |\n| --- | --- |\n| <kbd>M</kbd> | Maximize |\n\nAfter the table.")
        let style = attribute(.paragraphStyle, in: r.text, at: "After the table.") as? NSParagraphStyle
        #expect((style?.paragraphSpacingBefore ?? 0) > 0)
        let list = HelpMarkdown.render("- one\n- two\n\nAfter the list.")
        let item = attribute(.paragraphStyle, in: list.text, at: "two") as? NSParagraphStyle
        let first = attribute(.paragraphStyle, in: list.text, at: "one") as? NSParagraphStyle
        #expect((item?.paragraphSpacing ?? 0) > (first?.paragraphSpacing ?? 0))
        let para = HelpMarkdown.render("Before.\n\n| A | B |\n| --- | --- |\n| x | y |")
        let before = attribute(.paragraphStyle, in: para.text, at: "Before.") as? NSParagraphStyle
        #expect((before?.paragraphSpacing ?? 0) > 0)
        // No grid: cells have a line at the bottom only.
        let cell = attribute(.paragraphStyle, in: r.text, at: "Maximize") as? NSParagraphStyle
        let block = cell?.textBlocks.first as? NSTextTableBlock
        #expect(block?.width(for: .border, edge: .minX) == 0)
        #expect(block?.width(for: .border, edge: .maxX) == 0)
        #expect(block?.width(for: .border, edge: .minY) == 0)
        #expect((block?.width(for: .border, edge: .maxY) ?? 0) > 0)
    }

    @Test func columnsFitTheirText() {
        let widths = HelpMarkdown.columnWidths([[3, 12], [1, 80]], columns: 2)
        #expect(widths[0] < widths[1])
        #expect(widths.reduce(0, +) <= 100)
        #expect(widths[0] >= 20 * 0.9)
    }

    @Test func columnTakesItsWidestChip() {
        // A column whose share is too small for its chip grows to it; the others give the room back.
        let fitted = HelpMarkdown.fitMinimums([30, 64], [45, 0])
        #expect(fitted[0] == 45)
        #expect(abs(fitted.reduce(0, +) - 94) < 0.001)
        #expect(HelpMarkdown.fitMinimums([40, 54], [30, 0]) == [40, 54])
        // In a narrow Help, the Files table keeps "~/.hudlauncher.json.bak" on one line.
        let table =
            "| File | What it is |\n| --- | --- |\n| `~/.hudlauncher.json.bak` | "
            + String(
                repeating: "A copy of a config with problems, made before Settings first saved over it. ", count: 2)
            + "|"
        let text = HelpMarkdown.render(table, textWidth: 370).text
        var chip: CGFloat = 0
        var cellWidth: CGFloat = 0
        text.enumerateAttribute(.helpCode, in: NSRange(location: 0, length: text.length)) { value, range, _ in
            guard value != nil else { return }
            chip = HelpMarkdown.widestUnbreakableCode(text.attributedSubstring(from: range))
            let style = text.attribute(.paragraphStyle, at: range.location, effectiveRange: nil) as? NSParagraphStyle
            cellWidth = (style?.textBlocks.first?.value(for: .width) ?? 0) / 100 * 370
        }
        #expect(chip > 0)
        #expect(cellWidth - 14 >= chip)
    }

    @Test func helpUsesKbd() throws {
        let text = HelpMarkdown.stripComments(try Self.bundledHelp())
        var inFence = false
        var lines: [String] = []
        for line in text.components(separatedBy: "\n") {
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") { inFence.toggle(); continue }
            if !inFence { lines.append(line) }
        }
        let symbols = CharacterSet(charactersIn: "⌃⌥⇧⌘")
        let combo = try Regex("(?i)^(ctrl|control|opt|option|alt|shift|cmd|command|fn)\\+\\S")
        var codeKeys: [String] = []
        var bare: [String] = []
        for line in lines {
            for match in line.matches(of: try Regex("`([^`]+)`")) {
                let code = String(line[match.range]).trimmingCharacters(in: CharacterSet(charactersIn: "`"))
                if code.rangeOfCharacter(from: symbols) != nil || code.firstMatch(of: combo) != nil {
                    codeKeys.append(code)
                }
            }
            guard !line.trimmingCharacters(in: .whitespaces).hasPrefix("|") else { continue }
            for match in line.matches(of: try Regex("<kbd>([^<]*)</kbd>")) {
                let key = String(line[match.range]).replacingOccurrences(of: "<kbd>", with: "")
                    .replacingOccurrences(of: "</kbd>", with: "")
                let isCombo = key.count > 1 && key.rangeOfCharacter(from: symbols) != nil
                if isCombo, !line[match.range.upperBound...].hasPrefix(" (") { bare.append(key) }
            }
        }
        #expect(codeKeys.isEmpty, "key combos in backticks: \(codeKeys)")
        #expect(bare.isEmpty, "combos without their words: \(bare)")
    }

    @Test func contentsFromHeadings() throws {
        let md = """
            # Help

            ## Contents

            - [Concepts](#concepts)
            - [What can't be bound, and why](#what-cant-be-bound-and-why)

            ## Concepts

            ### Not in the rail

            ## Recipes: everyday pains, solved

            ## What can't be bound, and why
            """
        let r = HelpMarkdown.render(md)
        #expect(
            r.contents.map(\.anchor) == ["concepts", "recipes-everyday-pains-solved", "what-cant-be-bound-and-why"])
        #expect(r.contents.map(\.railTitle) == ["Concepts", "Recipes", "What can't be bound"])
        for heading in r.contents {
            #expect(r.anchors[heading.anchor] == heading.location)
            #expect((r.text.string as NSString).substring(from: heading.location).hasPrefix(heading.title + "\n"))
        }
        // The Contents list itself is not shown: the rail is.
        #expect(!r.text.string.contains("Contents"))
        #expect(r.anchors["contents"] == nil)
        // The bundled Help: every second-level heading but Contents, in order.
        let help = try Self.bundledHelp()
        let expected = help.components(separatedBy: "\n").filter { $0.hasPrefix("## ") && $0 != "## Contents" }
            .map { HelpMarkdown.anchor(String($0.dropFirst(3))) }
        let bundled = HelpMarkdown.render(help).contents
        #expect(bundled.map(\.anchor) == expected)
        #expect(bundled.first?.anchor == "concepts")
    }

    @Test func recipesAreCards() {
        let md = """
            ## Concepts

            ### Outside

            Not a card.

            ## Recipes: everyday pains, solved

            Intro, not a card.

            ### First recipe

            **The pain:** one.

            **The fix:** two.

            1. step one
            2. step two

            ### Second recipe

            **The pain:** three.

            ## Binding a key

            After the recipes.
            """
        let r = HelpMarkdown.render(md)
        func card(_ needle: String) -> Int? { attribute(.helpCard, in: r.text, at: needle) as? Int }
        #expect(card("Not a card.") == nil)
        #expect(card("Outside") == nil)
        #expect(card("Intro, not a card.") == nil)
        #expect(card("Recipes") == nil)
        let first = card("First recipe")
        #expect(first != nil)
        for needle in ["The pain: one.", "The fix: two.", "step one", "step two"] {
            #expect(card(needle) == first, "\(needle)")
        }
        let second = card("Second recipe")
        #expect(second != nil && second != first)
        #expect(card("three.") == second)
        #expect(card("Binding a key") == nil)
        #expect(card("After the recipes.") == nil)
        // The card's text sits inside its padding.
        let style = attribute(.paragraphStyle, in: r.text, at: "The fix: two.") as? NSParagraphStyle
        #expect(style?.headIndent == HelpMarkdown.Card.padding)
        #expect(style?.tailIndent == -HelpMarkdown.Card.padding)
        // Laid out, each card is one box around its lines.
        let storage = NSTextStorage(attributedString: r.text)
        let layout = HelpLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: NSSize(width: 480, height: CGFloat.greatestFiniteMagnitude))
        layout.addTextContainer(container)
        layout.ensureLayout(for: container)
        let boxes = layout.cardBoxes(forGlyphRange: layout.glyphRange(for: container))
        #expect(boxes.count == 2)
        if boxes.count == 2 { #expect(boxes[0].maxY < boxes[1].minY) }
    }

    @Test func searchFindsAndWraps() {
        let text = "Secure input. Press Mouse\u{00A0}4. secure again, Sécure."
        let first = HelpSearch.match(of: "secure", in: text, from: 0)
        #expect(first == NSRange(location: 0, length: 6))
        let second = HelpSearch.match(of: "SECURE", in: text, from: NSMaxRange(first!))
        #expect(second?.location == (text as NSString).range(of: "secure again").location)
        let third = HelpSearch.match(of: "secure", in: text, from: NSMaxRange(second!))
        #expect(third?.location == (text as NSString).range(of: "Sécure").location)
        // Past the last match it wraps to the first.
        #expect(HelpSearch.match(of: "secure", in: text, from: NSMaxRange(third!)) == first)
        // Backwards: the one before, wrapping to the last.
        #expect(HelpSearch.match(of: "secure", in: text, from: second!.location, backwards: true) == first)
        #expect(HelpSearch.match(of: "secure", in: text, from: 0, backwards: true) == third)
        // A key cap's non-breaking space matches a typed space.
        #expect(HelpSearch.match(of: "mouse 4", in: text, from: 0)?.location == 20)
        #expect(HelpSearch.match(of: "nothing", in: text, from: 0) == nil)
        #expect(HelpSearch.match(of: "", in: text, from: 0) == nil)
    }

    @Test func railMarksHeadingBeingRead() {
        let tops: [CGFloat] = [100, 500, 900]
        #expect(HelpRail.entryBeingRead(tops: tops, visibleTop: 0) == 0)
        #expect(HelpRail.entryBeingRead(tops: tops, visibleTop: 482) == 1)
        #expect(HelpRail.entryBeingRead(tops: tops, visibleTop: 470) == 0)
        #expect(HelpRail.entryBeingRead(tops: tops, visibleTop: 5000) == 2)
        #expect(HelpRail.entryBeingRead(tops: [], visibleTop: 0) == nil)
    }

    @Test func bundledHelpRenders() throws {
        let r = HelpMarkdown.render(try Self.bundledHelp())
        #expect(!r.text.string.contains("<!--"))
        // Every contents link points to a heading that exists.
        var missing: [String] = []
        r.text.enumerateAttribute(.link, in: NSRange(location: 0, length: r.text.length)) { value, _, _ in
            if let target = value as? String, target.hasPrefix("#"), r.anchors[String(target.dropFirst())] == nil {
                missing.append(target)
            }
        }
        #expect(missing.isEmpty, "\(missing)")
    }
}
